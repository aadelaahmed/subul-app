import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/common/widgets.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/import/clip_import.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/features/suggestions/my_suggestions_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// Short or long: the model and its guess, the bab filter, the suggest form's choice, and the admin's
/// ways to change it.
void main() {
  group('the model', () {
    test('reads short and long, and nothing else', () {
      expect(ClipLength.parse('short'), ClipLength.short);
      expect(ClipLength.parse('long'), ClipLength.long);
      expect(ClipLength.parse('medium'), isNull);
      expect(ClipLength.parse(null), isNull);
    });

    test('guesses like the server: Shorts, Reels and TikToks are short', () {
      for (final url in [
        'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        'youtube.com/shorts/dQw4w9WgXcQ?si=x',
        'https://vm.tiktok.com/ZMabc/',
        'https://www.instagram.com/someone/reel/C1abc/',
        'https://www.facebook.com/reel/123',
      ]) {
        expect(ClipLength.isShortFormLink(url), isTrue, reason: url);
        expect(ClipLength.guess(url, durationSec: 3600), ClipLength.short, reason: url);
      }
      for (final url in ['https://youtu.be/dQw4w9WgXcQ', 'https://notyoutube.com/shorts/x', 'https://www.instagram.com/p/C1/']) {
        expect(ClipLength.isShortFormLink(url), isFalse, reason: url);
      }
    });

    test('three minutes or less is short; an unknown length is long', () {
      const url = 'https://youtu.be/dQw4w9WgXcQ';
      expect(ClipLength.guess(url, startSec: 100, endSec: 280), ClipLength.short);
      expect(ClipLength.guess(url, startSec: 100, endSec: 281), ClipLength.long);
      expect(ClipLength.guess(url, durationSec: 150), ClipLength.short);
      expect(ClipLength.guess(url), ClipLength.long);
    });

    test('a clip carries its length; an older server\'s clip is guessed', () {
      expect(Clip.fromJson(clipJson(1, length: 'short')).length, ClipLength.short);
      expect(Clip.fromJson(clipJson(1, start: 10, end: 70)).length, ClipLength.short); // no 'length' sent
      expect(Clip.fromJson(clipJson(1)).length, ClipLength.long);
    });

    test('a bab counts both kinds; an older server shows no filter', () {
      final both = Bab.fromJson(babJson(1, 'b', 'B', clips: 5, short: 2));
      expect((both.shortCount, both.longCount, both.hasBothLengths), (2, 3, true));
      expect(both.countOf(null), 5);
      final old = Bab.fromJson(babJson(1, 'b', 'B', clips: 5));
      expect((old.shortCount, old.longCount, old.hasBothLengths), (0, 5, false));
    });

    test('the server says "length" when the field is missing', () {
      expect(fieldMessage('length'), 'اختر: مقطع قصير أو فيديو طويل.');
    });
  });

  group('bab screen', () {
    FakeBackend backendFor(Map<String, dynamic> bab) {
      final backend = FakeBackend();
      backend.routes['GET /api/v1/babs/tawba/clips'] = (r) => FakeBackend.json({
            'bab': bab,
            'items': switch (r.url.queryParameters['length']) {
              'short' => [clipJson(2, length: 'short')],
              'long' => [clipJson(1, length: 'long'), clipJson(3, length: 'long')],
              _ => [clipJson(1, length: 'long'), clipJson(2, length: 'short'), clipJson(3, length: 'long')],
            },
            'nextCursor': null,
          }, 200);
      return backend;
    }

    testWidgets('each card says short or long; chips list only one kind', (tester) async {
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 3, short: 1);
      final backend = backendFor(bab);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
      await tester.pumpAndSettle();

      expect(find.text('مقطع 1'), findsOneWidget);
      expect(find.widgetWithText(LengthTag, 'قصير'), findsOneWidget);
      expect(find.widgetWithText(LengthTag, 'طويل'), findsNWidgets(2));
      expect(find.text('الكل (3)'), findsOneWidget);

      await tester.tap(find.text('قصيرة (1)'));
      await tester.pumpAndSettle();
      expect(backend.requests.last.url.queryParameters['length'], 'short');
      expect(find.text('مقطع 2'), findsOneWidget);
      expect(find.text('مقطع 1'), findsNothing);

      await tester.tap(find.text('طويلة (2)'));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 1'), findsOneWidget);
      expect(find.text('مقطع 2'), findsNothing);

      await tester.tap(find.text('الكل (3)'));
      await tester.pumpAndSettle();
      expect(backend.requests.last.url.queryParameters.containsKey('length'), isFalse);
      expect(find.text('مقطع 2'), findsOneWidget);
    });

    testWidgets('a bab with one kind only shows no chips', (tester) async {
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 3, short: 0);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backendFor(bab)));
      await tester.pumpAndSettle();
      expect(find.byType(LengthFilter), findsNothing);
    });

    testWidgets('a page asked for under the old filter is thrown away', (tester) async {
      final bab = babJson(1, 'tawba', 'باب التوبة', clips: 3, short: 1);
      final backend = backendFor(bab);
      await tester.pumpWidget(wrap(BabScreen(bab: Bab.fromJson(bab)), backend: backend));
      await tester.pumpAndSettle();

      backend.hold = Completer<void>();
      await tester.tap(find.text('طويلة (2)'));
      await tester.pump();
      await tester.tap(find.text('قصيرة (1)')); // before the long page arrives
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

  group('suggest form', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('POST /api/v1/submissions', {
          'id': 9, 'url': 'u', 'babId': 1, 'babName': 'باب التوبة', 'startSec': null, 'endSec': null,
          'length': 'short', 'reason': 'r', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': '2026-12-09T18:00:00Z', 'reviewNote': null, 'clipId': null,
        });
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> typeIn(WidgetTester tester, String label, String text) async {
      await tester.enterText(find.widgetWithText(TextFormField, label), text);
      await tester.pump();
    }

    Future<void> send(WidgetTester tester) async {
      await typeIn(tester, 'لماذا يناسب هذا الباب؟', 'هذا الجزء يشرح التوبة بوضوح');
      await reveal(tester, find.text('أرسل الاقتراح'));
      await tester.tap(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();
    }

    ClipLength? picked(WidgetTester tester) => tester.widget<LengthChoice>(find.byType(LengthChoice)).value;

    testWidgets('nothing is picked for a plain link, and sending asks to pick', (tester) async {
      final backend = await open(tester);
      await typeIn(tester, 'رابط الفيديو', 'https://youtu.be/dQw4w9WgXcQ');
      await send(tester);
      expect(backend.count('POST /api/v1/submissions'), 0);
      await reveal(tester, find.text('اختر: مقطع قصير أو فيديو طويل.'));
      expect(find.text('اختر: مقطع قصير أو فيديو طويل.'), findsOneWidget);

      await tester.ensureVisible(find.text('فيديو طويل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فيديو طويل'));
      await tester.pump();
      expect(find.text('اختر: مقطع قصير أو فيديو طويل.'), findsNothing);
      await send(tester);
      expect(jsonDecode(backend.requests.last.body)['length'], 'long');
    });

    testWidgets('a Shorts link picks short and says why', (tester) async {
      final backend = await open(tester);
      await typeIn(tester, 'رابط الفيديو', 'https://youtube.com/shorts/dQw4w9WgXcQ');
      await reveal(tester, find.text('مقطع قصير'));
      expect(find.textContaining('اخترناه لأن الرابط مقطع قصير'), findsOneWidget);
      expect(picked(tester), ClipLength.short);
      await send(tester);
      expect(jsonDecode(backend.requests.last.body)['length'], 'short');
    });

    testWidgets('times decide when the link does not, until the user picks', (tester) async {
      final backend = await open(tester);
      await typeIn(tester, 'رابط الفيديو', 'https://youtu.be/dQw4w9WgXcQ');
      await typeIn(tester, 'من (اختياري)', '10:00');
      await typeIn(tester, 'إلى (اختياري)', '25:00');
      await reveal(tester, find.text('فيديو طويل'));
      expect(picked(tester), ClipLength.long);
      await typeIn(tester, 'إلى (اختياري)', '12:00');
      expect(picked(tester), ClipLength.short);

      await tester.ensureVisible(find.text('فيديو طويل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فيديو طويل')); // the user's own pick
      await tester.pump();
      await typeIn(tester, 'إلى (اختياري)', '11:00');
      expect(picked(tester), ClipLength.long, reason: 'a guess never overrides the user');
      await send(tester);
      expect(jsonDecode(backend.requests.last.body)['length'], 'long');
    });
  });

  testWidgets('my suggestions show what was chosen', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/me/submissions', {
        'items': [
          {
            'id': 1, 'url': 'https://youtu.be/x', 'babId': 1, 'babName': 'باب الصبر', 'startSec': null, 'endSec': null,
            'length': 'short', 'reason': 'سبب', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
            'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6)).toIso8601String(),
            'reviewNote': null, 'clipId': null,
          }
        ],
        'nextCursor': null,
      });
    await tester.pumpWidget(wrap(const Scaffold(body: MySuggestionsScreen()), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(LengthTag, 'قصير'), findsOneWidget);
  });

  group('admin', () {
    Map<String, dynamic> ranked(int id, String length) =>
        {'clip': clipJson(id, length: length), 'sortKey': id, 'published': true};

    testWidgets('the tag in a bab\'s list switches the clip to the other length', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs/1/clips', [ranked(1, 'long'), ranked(2, 'short')])
        ..on('PUT /api/v1/admin/clips/1/length',
            {'clip': clipJson(1, length: 'short'), 'published': true, 'babIds': [1]});
      final bab = AdminBab.fromJson({
        'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true,
        'clipCount': 2,
      });
      await tester.pumpWidget(
          wrap(AdminBabScreen(bab: bab), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip(LengthTag.switchLabel(ClipLength.long)));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body), {'length': 'short'});
      expect(find.widgetWithText(LengthTag, 'قصير'), findsNWidgets(2));
      expect(find.text('صار «مقطع 1» مقطع قصير.'), findsOneWidget);
    });

    testWidgets('the editor shows the clip\'s length and saves a change', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 1},
        ])
        ..on('GET /api/v1/admin/clips/1', {'clip': clipJson(1, length: 'long'), 'published': true, 'babIds': [1]})
        ..on('PUT /api/v1/admin/clips/1', {'clip': clipJson(1, length: 'short'), 'published': true, 'babIds': [1]});
      await tester.pumpWidget(wrap(_opener(const ClipEditorScreen(clipId: 1)),
          backend: backend, session: await signedInSession(admin: true)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await reveal(tester, find.text('مقطع قصير'));
      await tester.tap(find.text('مقطع قصير'));
      await reveal(tester, find.text('حفظ'));
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body)['length'], 'short');
    });

    testWidgets('a new clip from a Shorts link starts as short', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 0},
        ])
        ..on('GET /api/v1/sources', []);
      await tester.pumpWidget(wrap(const ClipEditorScreen(babId: 1),
          backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtube.com/shorts/dQw4w9WgXcQ');
      await tester.pump();
      await reveal(tester, find.text('مقطع قصير'));
      final choice = tester.widget<LengthChoice>(find.byType(LengthChoice));
      expect(choice.value, ClipLength.short);
    });

    testWidgets('review shows the sender\'s choice and accepting can correct it', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/submissions', [
          {
            'videoKey': 'youtube:dQw4w9WgXcQ', 'count': 1, 'earliestExpiresAt': '2026-12-09T18:00:00Z',
            'existingClips': [],
            'items': [
              {
                'id': 7, 'userId': 2, 'userName': 'سارة', 'url': 'https://youtu.be/dQw4w9WgXcQ',
                'videoKey': 'youtube:dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب الرجاء', 'startSec': null,
                'endSec': null, 'length': 'short', 'reason': 'أعاد لي الأمل', 'status': 'pending',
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
      expect(find.widgetWithText(LengthTag, 'قصير'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
      await tester.pumpAndSettle();
      expect(find.text('اختاره المرسل: مقطع قصير'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل');
      await tester.ensureVisible(find.text('فيديو طويل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فيديو طويل'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'قبول').last);
      await tester.pumpAndSettle();

      final body = jsonDecode(backend.requests.singleWhere((r) => r.method == 'POST').body);
      expect(body['length'], 'long');
    });

    test('an import row may say short or long', () {
      final sheet = parseImport('الباب\tالرابط\tالعنوان\tالنوع\n'
          'tawba\thttps://youtu.be/a\tأ\tقصير\n'
          'tawba\thttps://youtu.be/b\tب\tlong\n'
          'tawba\thttps://youtu.be/c\tج\t\n'
          'tawba\thttps://youtu.be/d\tد\tوسط\n');
      expect(sheet.rows.map((r) => r.length).toList(), [ClipLength.short, ClipLength.long, null, null]);
      expect(sheet.rows[3].problems.single, contains('النوع غير مفهوم'));
      expect(sheet.readyCount, 3);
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
