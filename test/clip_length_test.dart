import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/length_bands.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// Short, medium or long: the model, the bab filter, the suggest form's choice, and the admin's ways to
/// choose and change it. Nothing is guessed.
void main() {
  group('the model', () {
    test('reads the three kinds, and nothing else', () {
      expect(ClipLength.parse('short'), ClipLength.short);
      expect(ClipLength.parse('medium'), ClipLength.medium);
      expect(ClipLength.parse('long'), ClipLength.long);
      expect(ClipLength.parse('tiny'), isNull);
      expect(ClipLength.parse(null), isNull);
      expect(ClipLength.values.map((l) => l.choice), ['مقطع قصير', 'مقطع متوسط', 'فيديو طويل']);
    });

    test('a clip carries its length; an older server\'s clip counts as long', () {
      expect(Clip.fromJson(clipJson(1, length: 'medium')).length, ClipLength.medium);
      expect(Clip.fromJson(clipJson(1, start: 10, end: 70)).length, ClipLength.long); // nothing guessed
    });

    test('a bab counts each kind; an older server shows no filter', () {
      final bab = Bab.fromJson(babJson(1, 'b', 'B', clips: 6, short: 2, medium: 1));
      expect((bab.shortCount, bab.mediumCount, bab.longCount), (2, 1, 3));
      expect(bab.lengths, ClipLength.values);
      expect(bab.hasSeveralLengths, isTrue);
      expect(Bab.fromJson(babJson(1, 'b', 'B', clips: 5, short: 0, medium: 5)).hasSeveralLengths, isFalse);
      final old = Bab.fromJson(babJson(1, 'b', 'B', clips: 5));
      expect((old.shortCount, old.mediumCount, old.longCount, old.hasSeveralLengths), (0, 0, 5, false));
    });

    test('the minutes come from the server; nonsense falls back to 8 and 45', () {
      expect(LengthBands.fromJson({'shortUnderMinutes': 5, 'longOverMinutes': 30}),
          const LengthBands(shortUnderMinutes: 5, longOverMinutes: 30));
      expect(LengthBands.fromJson({}), LengthBands.defaults);
      expect(LengthBands.fromJson({'shortUnderMinutes': 20, 'longOverMinutes': 10}), LengthBands.defaults);
      expect(LengthBands.defaults, const LengthBands(shortUnderMinutes: 8, longOverMinutes: 45));
      expect(ClipLength.short.hint(const LengthBands(shortUnderMinutes: 2, longOverMinutes: 11)), 'أقل من دقيقتين');
      expect(ClipLength.medium.hint(const LengthBands(shortUnderMinutes: 2, longOverMinutes: 11)), 'من 2 إلى 11 دقيقة');
    });

    test('the app asks the server for the minutes, and keeps them when it cannot', () async {
      addTearDown(() => lengthBands.value = LengthBands.defaults);
      final backend = FakeBackend()..on('GET /api/v1/clip-lengths', {'shortUnderMinutes': 6, 'longOverMinutes': 40});
      final api = SubulApi(ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client, token: () => null));
      await refreshLengthBands(api);
      expect(lengthBands.value, const LengthBands(shortUnderMinutes: 6, longOverMinutes: 40));

      backend.fail('GET /api/v1/clip-lengths', 503);
      await refreshLengthBands(api);
      expect(lengthBands.value, const LengthBands(shortUnderMinutes: 6, longOverMinutes: 40), reason: 'kept');
    });

    test('a length the server can\'t compute has Arabic words', () {
      expect(fieldMessage('length'), 'لم نعرف مدة هذا المقطع: أضف وقت النهاية، أو اختر قصير أو متوسط أو طويل.');
    });

    test('the app previews the server\'s rule', () {
      const b = LengthBands.defaults;
      expect(b.classify(startSec: 0, endSec: 8 * 60 - 1), ClipLength.short);
      expect(b.classify(startSec: 0, endSec: 8 * 60), ClipLength.medium);
      expect(b.classify(startSec: 0, endSec: 45 * 60), ClipLength.medium);
      expect(b.classify(startSec: 0, endSec: 45 * 60 + 1), ClipLength.long);
      expect(b.classify(durationSec: 3600, startSec: 3300), ClipLength.short); // the last 5 minutes
      expect(b.classify(startSec: 0, url: 'https://youtube.com/shorts/x'), ClipLength.short);
      expect(b.classify(startSec: 0, url: 'https://www.instagram.com/a/reel/X/'), ClipLength.short);
      expect(b.classify(startSec: 0, url: 'https://fb.watch/x/'), isNull);
    });
  });

  group('bab screen', () {
    FakeBackend backendFor(Map<String, dynamic> bab) {
      final backend = FakeBackend();
      backend.routes['GET /api/v1/babs/tawba/clips'] = (r) => FakeBackend.json({
            'bab': bab,
            'items': switch (r.url.queryParameters['length']) {
              'short' => [clipJson(2, length: 'short')],
              'medium' => [clipJson(4, length: 'medium')],
              'long' => [clipJson(1, length: 'long'), clipJson(3, length: 'long')],
              _ => [clipJson(1, length: 'long'), clipJson(2, length: 'short'), clipJson(3, length: 'long'),
                  clipJson(4, length: 'medium')],
            },
            'nextCursor': null,
          }, 200);
      return backend;
    }

    testWidgets('each card names its kind; chips list only one kind', (tester) async {
      useViewport(tester, const Size(800, 2400)); // the bab's header is tall: every card must be built
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 4, short: 1, medium: 1);
      final backend = backendFor(bab);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
      await tester.pumpAndSettle();

      expect(find.text('مقطع 1'), findsOneWidget);
      expect(find.widgetWithText(LengthTag, 'قصير'), findsOneWidget);
      expect(find.widgetWithText(LengthTag, 'متوسط'), findsOneWidget);
      expect(find.widgetWithText(LengthTag, 'طويل'), findsNWidgets(2));
      expect(find.text('الكل 4'), findsOneWidget);

      await tester.tap(find.text('متوسطة 1'));
      await tester.pumpAndSettle();
      expect(backend.requests.last.url.queryParameters['length'], 'medium');
      expect(find.text('مقطع 4'), findsOneWidget);
      expect(find.text('مقطع 1'), findsNothing);

      await tester.tap(find.text('قصيرة 1'));
      await tester.pumpAndSettle();
      expect(backend.requests.last.url.queryParameters['length'], 'short');
      expect(find.text('مقطع 2'), findsOneWidget);
      expect(find.text('مقطع 1'), findsNothing);

      await tester.tap(find.text('طويلة 2'));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 1'), findsOneWidget);
      expect(find.text('مقطع 2'), findsNothing);

      await tester.tap(find.text('الكل 4'));
      await tester.pumpAndSettle();
      expect(backend.requests.last.url.queryParameters.containsKey('length'), isFalse);
      expect(find.text('مقطع 2'), findsOneWidget);
    });

    testWidgets('a kind with no clips here has no chip', (tester) async {
      final two = babJson(1, 'tawba', 'باب التوبة', clips: 3, short: 1);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(two)), backend: backendFor(two)));
      await tester.pumpAndSettle();
      expect(find.text('قصيرة 1'), findsOneWidget);
      expect(find.textContaining('متوسطة'), findsNothing);
    });

    testWidgets('a bab with one kind only shows no chips', (tester) async {
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 3, short: 0);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backendFor(bab)));
      await tester.pumpAndSettle();
      expect(find.byType(LengthFilter), findsNothing);
    });

    testWidgets('a page asked for under the old filter is thrown away', (tester) async {
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 4, short: 1, medium: 1);
      final backend = backendFor(bab);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
      await tester.pumpAndSettle();

      backend.hold = Completer<void>();
      await tester.tap(find.text('طويلة 2'));
      await tester.pump();
      await tester.tap(find.text('قصيرة 1')); // before the long page arrives
      await tester.pump();
      backend.hold!.complete();
      backend.hold = null;
      await tester.pumpAndSettle();

      expect(find.text('مقطع 2'), findsOneWidget);
      expect(find.text('مقطع 1'), findsNothing);
      expect(find.text('مقطع 3'), findsNothing);
    });

    testWidgets('the clip screen names the kind and counts within the filter', (tester) async {
      await tester.pumpWidget(wrap(
          ClipScreen(
            bab: Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 9, short: 2)),
            clips: [Clip.fromJson(clipJson(2, length: 'short'))],
            index: 0,
            total: 2,
          ),
          backend: FakeBackend()));
      await tester.pumpAndSettle();
      expect(find.text('مقطع قصير'), findsOneWidget);
      expect(find.text('باب التوبة · 1 من 2'), findsOneWidget);
    });
  });

  testWidgets('the suggest form asks nothing about length and sends none', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
      ..on('POST /api/v1/submissions', {
        'id': 9, 'url': 'u', 'babId': 1, 'babName': 'باب التوبة', 'startSec': null, 'endSec': null,
        'length': 'short', 'reason': 'r', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
        'expiresAt': '2026-12-09T18:00:00Z', 'reviewNote': null, 'clipId': null,
      });
    await tester.pumpWidget(wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    expect(find.byType(LengthChoice), findsNothing);
    await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtube.com/shorts/dQw4w9WgXcQ');
    await tester.enterText(find.widgetWithText(TextFormField, 'لماذا يناسب هذا الباب؟ (اختياري)'), 'هذا الجزء يشرح التوبة بوضوح');
    await reveal(tester, find.text('أرسل الاقتراح'));
    await tester.tap(find.text('أرسل الاقتراح'));
    await tester.pumpAndSettle();
    expect(jsonDecode(backend.requests.last.body).containsKey('length'), isFalse);
  });

  testWidgets('my suggestions show the computed length', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/me/submissions', {
        'items': [
          {
            'id': 1, 'url': 'https://youtu.be/x', 'babId': 1, 'babName': 'باب الصبر', 'startSec': null, 'endSec': null,
            'length': 'medium', 'reason': 'سبب', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
            'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6)).toIso8601String(),
            'reviewNote': null, 'clipId': null,
          }
        ],
        'nextCursor': null,
      });
    await tester.pumpWidget(wrap(const Scaffold(body: MySuggestionsScreen()), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(LengthTag, 'متوسط'), findsOneWidget);
  });

  group('admin', () {
    Map<String, dynamic> ranked(int id, String length) =>
        {'clip': clipJson(id, length: length), 'sortKey': id, 'published': true};

    testWidgets('the tag in a bab\'s list opens a menu that gives the clip another length', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs/1/clips', [ranked(1, 'long'), ranked(2, 'short')])
        ..on('PUT /api/v1/admin/clips/1/length',
            {'clip': clipJson(1, length: 'medium'), 'published': true, 'babIds': [1]});
      final bab = AdminBab.fromJson({
        'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true,
        'clipCount': 2,
      });
      await tester.pumpWidget(
          wrap(AdminBabScreen(bab: bab), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip(LengthTag.changeLabel).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('مقطع متوسط').last);
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body), {'length': 'medium'});
      expect(find.widgetWithText(LengthTag, 'متوسط'), findsOneWidget);
      expect(find.text('صار «مقطع 1» مقطع متوسط.'), findsOneWidget);
    });

    testWidgets('the editor shows the clip\'s length and saves a change', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 1},
        ])
        ..on('GET /api/v1/admin/clips/1', {'clip': clipJson(1, length: 'long'), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1', {'clip': clipJson(1, length: 'medium'), 'published': true, 'babIds': [1]});
      await tester.pumpWidget(wrap(_opener(const ClipEditorScreen(clipId: 1)),
          backend: backend, session: await signedInSession(admin: true)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(tester.widget<LengthChoice>(find.byType(LengthChoice)).value, ClipLength.long);
      await reveal(tester, find.text('مقطع متوسط'));
      await tester.tap(find.text('مقطع متوسط'));
      await reveal(tester, find.text('حفظ'));
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body)['length'], 'medium');
    });

    FakeBackend newClipBackend() => FakeBackend()
      ..on('GET /api/v1/admin/babs', [
        {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 0},
      ])
      ..on('GET /api/v1/sources', []);

    Future<void> openNew(WidgetTester tester, FakeBackend backend) async {
      await tester.pumpWidget(wrap(_opener(const ClipEditorScreen(babId: 1)),
          backend: backend, session: await signedInSession(admin: true)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new clip says what the times give and sends no length unless the admin picks', (tester) async {
      final backend = newClipBackend()
        ..on('POST /api/v1/admin/clips', {'clip': clipJson(1, length: 'short'), 'published': true, 'babIds': [1]},
            status: 201);
      await openNew(tester, backend);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://fb.watch/x/');
      await tester.pump();
      expect(find.text('لم نعرف مدة الفيديو بعد: أضف وقت النهاية، أو اختر النوع بنفسك.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtube.com/shorts/dQw4w9WgXcQ');
      await tester.pump();
      expect(find.text('يُحسب تلقائيًا: مقطع قصير. اختر نوعًا آخر إن أردت.'), findsOneWidget);
      expect(tester.widget<LengthChoice>(find.byType(LengthChoice)).value, isNull);

      await tester.enterText(find.widgetWithText(TextFormField, 'عنوان المقطع'), 'عنوان');
      await reveal(tester, find.text('أضف المقطع'));
      await tester.tap(find.text('أضف المقطع'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body)['length'], isNull);
    });

    testWidgets('a length the server can\'t compute is asked for under the choice', (tester) async {
      final backend = newClipBackend()
        ..on('POST /api/v1/admin/clips', {'status': 400, 'detail': 'length', 'errors': {'length': 'unknown'}},
            status: 400);
      await openNew(tester, backend);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://fb.watch/x/');
      await tester.enterText(find.widgetWithText(TextFormField, 'عنوان المقطع'), 'عنوان');
      await reveal(tester, find.text('أضف المقطع'));
      await tester.tap(find.text('أضف المقطع'));
      await tester.pumpAndSettle();
      expect(find.text(fieldMessage('length')!).hitTestable(), findsOneWidget);

      backend.on('POST /api/v1/admin/clips', {'clip': clipJson(1, length: 'medium'), 'published': true, 'babIds': [1]},
          status: 201);
      await tester.tap(find.text('مقطع متوسط'));
      await tester.pump();
      expect(find.text(fieldMessage('length')!), findsNothing);
      await reveal(tester, find.text('أضف المقطع'));
      await tester.tap(find.text('أضف المقطع'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body)['length'], 'medium');
    });

    testWidgets('the choice shows what each kind means, in the server\'s minutes', (tester) async {
      await openNew(tester, newClipBackend());
      await reveal(tester, find.text('أكثر من 45 دقيقة: درس أو حلقة كاملة'));
      expect(find.text('أقل من 8 دقائق'), findsOneWidget);
      expect(find.text('من 8 إلى 45 دقيقة'), findsOneWidget);

      addTearDown(() => lengthBands.value = LengthBands.defaults);
      lengthBands.value = const LengthBands(shortUnderMinutes: 5, longOverMinutes: 30);
      await tester.pump();
      expect(find.text('أقل من 5 دقائق'), findsOneWidget);
      expect(find.text('من 5 إلى 30 دقيقة'), findsOneWidget);
    });

    testWidgets('review shows the computed length; accepting sends it only when the admin changes it', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/submissions', [
          {
            'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
            'existingClips': [],
            'items': [
              {
                'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'https://youtu.be/dQw4w9WgXcQ',
                'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب الرجاء', 'startSec': null,
                'endSec': 1200, 'length': 'medium', 'reason': 'أعاد لي الأمل', 'status': 'pending',
                'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
              }
            ],
          }
        ])
        ..on('POST /api/v1/admin/submissions/7/accept', {
          'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'u', 'videoKey': 'k', 'babId': 1, 'babName': 'b',
          'reason': 'r', 'status': 'accepted', 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': '2026-12-09T18:00:00Z', 'clipId': 11,
        });
      await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(LengthTag, 'متوسط'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
      await tester.pumpAndSettle();
      expect(find.text('حُسب من الأوقات: مقطع متوسط. غيّره إن أردت.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل');
      // Settle first: typing schedules a caret scroll that would undo ensureVisible (the dialog is taller now).
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('فيديو طويل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فيديو طويل'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'قبول').last);
      await tester.pumpAndSettle();

      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body);
      expect(body['length'], 'long');
      expect(body['endSec'], 1200);
    });

    testWidgets('an unknown length: the admin sets the end time and the length follows', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/submissions', [
          {
            'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
            'existingClips': [],
            'items': [
              {
                'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'https://youtu.be/dQw4w9WgXcQ',
                'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب الرجاء', 'startSec': 60,
                'endSec': null, 'length': null, 'reason': 'أعاد لي الأمل', 'status': 'pending',
                'createdAt': '2026-12-02T18:00:00Z', 'expiresAt': '2026-12-09T18:00:00Z',
              }
            ],
          }
        ])
        ..on('POST /api/v1/admin/submissions/7/accept', {
          'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'u', 'videoKey': 'k', 'babId': 1, 'babName': 'b',
          'reason': 'r', 'status': 'accepted', 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': '2026-12-09T18:00:00Z', 'clipId': 11,
        });
      await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      expect(find.text('المدة غير معروفة'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل');
      await tester.pump();
      expect(find.text('افتح الرابط'), findsOneWidget);
      expect(find.text('لم نعرف المدة: أضف وقت النهاية بعد مشاهدة الرابط، أو اختر النوع.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'قبول').last).onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'إلى'), '4:00'); // three minutes from 1:00
      await tester.pump();
      expect(find.text('حُسب من الأوقات: مقطع قصير. غيّره إن أردت.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'قبول').last);
      await tester.pumpAndSettle();

      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body);
      expect(body['endSec'], 240);
      expect(body['startSec'], 60);
      expect(body['length'], isNull); // computed by the server from the times
    });
  });
}

/// A first screen with one button that opens [screen], so the screen can pop back after saving.
Widget _opener(Widget screen) => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
            child: const Text('open'),
          ),
        ),
      ),
    );
