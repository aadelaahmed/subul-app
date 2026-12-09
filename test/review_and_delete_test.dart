import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/review_item_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';

import 'helpers.dart';

/// Doc 39 (N14): the review list and page, the user editing a waiting suggestion while the admin has it open,
/// deleting several abwab at once, the suggest form's time hints, and a new clip's title read from its link.
void main() {
  group('review list', () {
    testWidgets('one row per suggestion, as the server orders them (newest first); no decision on the list',
        (tester) async {
      final backend = FakeBackend();
      onReview(backend, [
        submissionJson(8, reason: 'الأحدث', editedAt: '2026-12-03T10:00:00Z', version: 2),
        submissionJson(7, reason: 'الأقدم'),
      ]);
      backend.on('GET /api/v1/admin/submissions/list', [
        {'submission': submissionJson(8, reason: 'الأحدث', editedAt: '2026-12-03T10:00:00Z', version: 2),
          'picture': null, 'sameLinkCount': 3},
        {'submission': submissionJson(7, reason: 'الأقدم'), 'picture': null, 'sameLinkCount': 1},
      ]);
      await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('الأحدث')).dy, lessThan(tester.getTopLeft(find.text('الأقدم')).dy));
      expect(find.text('اقتُرح 3 مرات'), findsOneWidget, reason: 'only on the row whose link was sent more than once');
      expect(find.text('عدّله صاحبه'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'قبول'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'رفض'), findsNothing);

      await openReview(tester, 'الأقدم');
      expect(find.byType(ReviewItemScreen), findsOneWidget);
      expect(backend.count('GET /api/v1/admin/submissions/7'), 1);
    });
  });

  group('review page', () {
    testWidgets('the user changed it meanwhile: the decision is refused, the page shows what changed, '
        'and the next decision sends the new version', (tester) async {
      useViewport(tester, const Size(412, 1400));
      final backend = FakeBackend();
      onReview(backend, [submissionJson(7, reason: 'أعاد لي الأمل', startSec: 60, endSec: 300)]);
      await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      await openReview(tester, 'أعاد لي الأمل');

      // Meanwhile the user edits it: version 2, a new reason and end time.
      final edited = submissionJson(7, reason: 'سبب جديد', startSec: 60, endSec: 420, version: 2,
          editedAt: '2026-12-03T10:00:00Z');
      backend
        ..on('GET /api/v1/admin/submissions/7', {'submission': edited, 'picture': null, 'sameLinkCount': 1,
          'existingClips': []})
        ..fail('POST /api/v1/admin/submissions/7/reject', 409,
            detail: 'The suggestion changed since you opened it.', errors: {'version': 'changed'});
      await reveal(tester, find.widgetWithText(OutlinedButton, 'رفض'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'رفض'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'رفض').last);
      await tester.pumpAndSettle();

      expect(find.byType(ReviewItemScreen), findsOneWidget, reason: 'the page stays open');
      expect(find.text(ReviewItemScreen.changedMessage), findsNWidgets(2), reason: 'the card and the snackbar');
      expect(find.text('كان: أعاد لي الأمل'), findsOneWidget);
      expect(find.text('صار: سبب جديد'), findsOneWidget);
      expect(find.text('كان: 5:00'), findsOneWidget);
      expect(find.text('صار: 7:00'), findsOneWidget);
      final first = backend.requests.singleWhere((r) => r.url.path.endsWith('/reject'));
      expect(jsonDecode(first.body)['version'], 1);

      // Deciding again sends the version now on screen.
      backend.on('POST /api/v1/admin/submissions/7/reject', {...edited, 'status': 'rejected'});
      ScaffoldMessenger.of(tester.element(find.byType(ReviewItemScreen))).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await reveal(tester, find.widgetWithText(OutlinedButton, 'رفض'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'رفض'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'رفض').last);
      await tester.pumpAndSettle();
      final second = backend.requests.where((r) => r.url.path.endsWith('/reject')).last;
      expect(jsonDecode(second.body)['version'], 2);
      expect(find.byType(ReviewItemScreen), findsNothing, reason: 'decided: back on the list');
    });
  });

  group('the user edits a waiting suggestion', () {
    Map<String, dynamic> mine({String status = 'pending', int? clipId, int version = 1, String? editedAt}) => {
          'id': 1, 'url': 'https://youtu.be/dQw4w9WgXcQ', 'audioUrl': null, 'babId': 1, 'babName': 'باب الصبر',
          'startSec': 60, 'endSec': null, 'length': null, 'reason': 'سبب أول', 'status': status,
          'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6)).toIso8601String(),
          'reviewNote': null, 'clipId': clipId, 'version': version, 'editedAt': editedAt,
        };

    Future<FakeBackend> openMine(WidgetTester tester, List<Map<String, dynamic>> items) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/me/submissions', {'items': items, 'nextCursor': null})
        ..on('GET /api/v1/babs', [babJson(1, 'sabr', 'باب الصبر'), babJson(2, 'shukr', 'باب الشكر')]);
      await tester.pumpWidget(
          wrap(const Scaffold(body: MySuggestionsScreen()), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    testWidgets('the form opens filled in; saving sends the change and the list reloads', (tester) async {
      final backend = await openMine(tester, [mine()]);
      backend.on('PUT /api/v1/me/submissions/1', mine(version: 2, editedAt: '2026-12-03T10:00:00Z'));
      await reveal(tester, find.text(SuggestionCard.editLabel));
      await tester.tap(find.text(SuggestionCard.editLabel));
      await tester.pumpAndSettle();

      expect(find.text('عدّل اقتراحك'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'سبب أول'), findsOneWidget);
      expect(find.text('1:00'), findsOneWidget, reason: 'the start time, as sent');
      final reason = find.widgetWithText(TextFormField, 'لماذا يناسب هذا الباب؟ (اختياري)');
      await reveal(tester, reason);
      await tester.enterText(reason, 'سبب أوضح');
      await tester.pumpAndSettle();
      backend.on('GET /api/v1/me/submissions',
          {'items': [mine(version: 2, editedAt: '2026-12-03T10:00:00Z')], 'nextCursor': null});
      await reveal(tester, find.text('احفظ التعديل'));
      await tester.tap(find.text('احفظ التعديل'));
      await tester.pumpAndSettle();

      final put = backend.requests.singleWhere((r) => r.method == 'PUT');
      final body = jsonDecode(put.body) as Map;
      expect(body['reason'], 'سبب أوضح');
      expect(body['babId'], 1);
      expect(body['startSec'], 60);
      expect(find.text(SuggestForm.editSaved), findsOneWidget);
      expect(find.text('عدّلته بعد إرساله'), findsOneWidget);
      expect(backend.count('GET /api/v1/me/submissions'), 2);
    });

    testWidgets('reviewed before the edit was saved: says so, and stays on the form', (tester) async {
      final backend = await openMine(tester, [mine()]);
      backend.fail('PUT /api/v1/me/submissions/1', 409, detail: 'This suggestion was already reviewed.');
      await reveal(tester, find.text(SuggestionCard.editLabel));
      await tester.tap(find.text(SuggestionCard.editLabel));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('احفظ التعديل'));
      await tester.tap(find.text('احفظ التعديل'));
      await tester.pumpAndSettle();
      expect(find.text(SuggestForm.editTooLate), findsOneWidget);
      expect(find.text('عدّل اقتراحك'), findsOneWidget);
    });

    testWidgets('a link with its start in it (t=) opens in the form and says the start was found (doc 40)',
        (tester) async {
      await openMine(tester, [{...mine(), 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=2040s'}]);
      await reveal(tester, find.text(SuggestionCard.editLabel));
      await tester.tap(find.text(SuggestionCard.editLabel));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('عدّل اقتراحك'), findsOneWidget);
      expect(find.textContaining('وجدنا وقت البداية في الرابط: 34:00'), findsOneWidget);
    });

    testWidgets('only a waiting suggestion can be edited; an accepted one whose clip was deleted says so',
        (tester) async {
      await openMine(tester, [
        {...mine(status: 'accepted'), 'id': 2},
        {...mine(status: 'rejected'), 'id': 3},
      ]);
      expect(find.text(SuggestionCard.editLabel), findsNothing);
      expect(find.text(SuggestionCard.clipGoneNote), findsOneWidget);
    });
  });

  testWidgets('the suggest form: «من» shows 00:00 as its hint, «إلى» shows none', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'sabr', 'باب الصبر')]);
    await tester.pumpWidget(wrap(const SuggestScreen(), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    InputDecoration decoration(String label) => tester
        .widget<TextField>(find.descendant(of: find.widgetWithText(TextFormField, label), matching: find.byType(TextField)))
        .decoration!;
    await reveal(tester, find.widgetWithText(TextFormField, 'من (اختياري)'));
    expect(decoration('من (اختياري)').hintText, '00:00');
    expect(decoration('إلى (اختياري)').hintText, isNull);
  });

  testWidgets('a new clip: a pasted link is read by itself a moment later and fills the empty title', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [_adminBab(1, 'tawba', 'باب التوبة', published: true)])
      ..on('GET /api/v1/sources', [])
      ..on('POST /api/v1/admin/videos/resolve', {
        'video': {
          'id': 5, 'platform': 'youtube', 'externalId': 'dQw4w9WgXcQ', 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          'title': 'حلقة عن التوبة', 'channelTitle': null, 'durationSec': 3600, 'thumbnailUrl': null, 'sourceId': null,
          'fetchedAt': '2026-12-02T18:00:00Z',
        },
        'startSecInLink': null,
      });
    await tester.pumpWidget(
        wrap(const ClipEditorScreen(babId: 1), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ');
    await tester.pump(const Duration(milliseconds: 400));
    expect(backend.count('POST /api/v1/admin/videos/resolve'), 0, reason: 'waits for the typing to stop');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(backend.count('POST /api/v1/admin/videos/resolve'), 1);
    expect(tester.widget<TextField>(find.descendant(of: find.widgetWithText(TextFormField, 'عنوان المقطع'),
        matching: find.byType(TextField))).controller!.text, 'حلقة عن التوبة');
  });

  testWidgets('the dashboard: tick several abwab, see what goes with them, delete them together', (tester) async {
    useViewport(tester, viewports['large phone 412x915']!); // the list alone: wide screens also show the chosen bab
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [
        _adminBab(1, 'tawba', 'باب التوبة', published: true),
        _adminBab(2, 'sabr', 'باب الصبر', published: true),
        _adminBab(3, 'shukr', 'باب الشكر', published: true),
      ])
      ..on('GET /api/v1/admin/submissions', [])
      ..on('POST /api/v1/admin/babs/delete', {'babs': 2, 'clips': 3});
    await tester.pumpWidget(
        wrap(const AdminDashboardScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('${SelectionBar.startLabel} (الأبواب)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('باب التوبة'));
    await tester.tap(find.text('باب الصبر'));
    await tester.pump();
    expect(find.text('حُدّد 2'), findsOneWidget);
    await tester.tap(find.text(SelectionBar.deleteLabel));
    await tester.pumpAndSettle();
    expect(find.text('حذف 2 أبواب؟'), findsOneWidget);
    expect(find.textContaining('يُحذف معها 3 مقاطع ليست في أبواب أخرى.'), findsOneWidget);

    backend.on('GET /api/v1/admin/babs', [_adminBab(3, 'shukr', 'باب الشكر', published: true)]);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();

    final bodies = [
      for (final r in backend.requests)
        if (r.url.path == '/api/v1/admin/babs/delete') jsonDecode(r.body) as Map,
    ];
    expect(bodies.map((b) => b['dryRun']), [true, false]);
    expect(bodies.last['ids'], unorderedEquals([1, 2]));
    expect(find.text('حُذفت 2 أبواب'), findsOneWidget);
    expect(find.text('باب التوبة'), findsNothing);
    expect(find.text('باب الشكر'), findsOneWidget);
  });
}

Map<String, dynamic> _adminBab(int id, String slug, String name, {bool published = false}) =>
    {'id': id, 'slug': slug, 'name': name, 'description': null, 'sortOrder': 0, 'published': published, 'clipCount': 0};
