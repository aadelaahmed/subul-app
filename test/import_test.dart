import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/features/admin/import/clip_import.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

AdminBab _bab(int id, String slug, String name) => AdminBab.fromJson(
    {'id': id, 'slug': slug, 'name': name, 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 0});

void main() {
  group('reading a paste', () {
    test('cells copied from a sheet (tabs), Arabic headers in any order', () {
      final sheet = parseImport('العنوان\tالرابط\tالباب\tمن\tإلى\tالمصدر\n'
          'حين يطول البلاء\thttps://youtu.be/abc?t=2465\tباب الصبر\t\t48:15\tبودكاست وعي\n'
          'معنى التوبة\thttps://youtu.be/def\ttawba\t1:30\t\t\n');
      expect(sheet.error, isNull);
      expect(sheet.rows, hasLength(2));
      final first = sheet.rows[0];
      expect(first.line, 2);
      expect(first.title, 'حين يطول البلاء');
      expect(first.startSec, 2465); // from the link
      expect(first.endSec, 2895);
      expect(first.sourceName, 'بودكاست وعي');
      expect(sheet.rows[1].startSec, 90);
      expect(sheet.rows[1].sourceName, isNull);
      expect(sheet.readyCount, 2);
    });

    test('CSV with English headers and a quoted comma', () {
      final sheet = parseImport('bab,link,title,summary\n'
          'sabr,https://youtu.be/abc,"Patience, part 1","He says ""wait"""\n');
      expect(sheet.rows.single.title, 'Patience, part 1');
      expect(sheet.rows.single.summary, 'He says "wait"');
    });

    test('each row names its own problems; good rows stay ready', () {
      final sheet = parseImport('bab\tlink\ttitle\tstart\tend\n'
          'sabr\thttps://youtu.be/a\tGood\t\t\n'
          '\tnot a link\t\t\t\n'
          'sabr\thttps://youtu.be/b\tBad times\t5:00\t4:00\n'
          'sabr\thttps://youtu.be/c\tWeird\tsoon\t\n'
          'sabr\thttps://youtu.be/a\tSame again\t\t\n');
      expect(sheet.rows.map((r) => r.ok).toList(), [true, false, false, false, false]);
      expect(sheet.rows[1].problems, containsAll(['الباب فارغ', 'الرابط لا يبدأ بـ https://', 'العنوان فارغ']));
      expect(sheet.rows[2].problems, ['النهاية يجب أن تكون بعد البداية']);
      expect(sheet.rows[3].problems.single, contains('soon'));
      expect(sheet.rows[4].problems, ['مكرر مع السطر 2']);
    });

    test('a paste without the required columns says which are missing', () {
      expect(parseImport('').error, isNotNull);
      expect(parseImport('title\tlink\nx\thttps://y').error, contains('الباب'));
      expect(parseImport('bab\tlink\ttitle\n').error, isNotNull);
    });

    test('abwab are matched by name or address; unknown ones are reported', () {
      final sheet = parseImport('bab\tlink\ttitle\n'
          '  باب   الصبر \thttps://youtu.be/a\tA\n'
          'TAWBA\thttps://youtu.be/b\tB\n'
          'باب غير موجود\thttps://youtu.be/c\tC\n');
      resolveBabs(sheet, [_bab(1, 'sabr', 'باب الصبر'), _bab(2, 'tawba', 'باب التوبة')]);
      expect(sheet.rows.map((r) => r.babId).toList(), [1, 2, null]);
      expect(sheet.rows[2].problems.single, contains('باب غير موجود'));
    });
  });

  testWidgets('paste, preview, import: good rows are added, a missing source is created once', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [
        {'id': 1, 'slug': 'sabr', 'name': 'باب الصبر', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 0},
      ])
      ..on('GET /api/v1/sources', [])
      ..on('POST /api/v1/admin/sources', {'id': 9, 'name': 'وعي', 'url': null, 'imageUrl': null, 'description': null},
          status: 201)
      ..on('POST /api/v1/admin/clips', {
        'clip': clipJson(1),
        'published': true,
        'babIds': [1],
      }, status: 201);
    await tester.pumpWidget(wrap(const ImportScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.enterText(find.byType(TextField),
        'الباب\tالرابط\tالعنوان\tالمصدر\nباب الصبر\thttps://youtu.be/a?t=75\tأولى\tوعي\n'
        'باب الصبر\thttps://youtu.be/b\tثانية\tوعي\nباب آخر\thttps://youtu.be/c\tثالثة\t\n');
    await tester.tap(find.text('معاينة'));
    await tester.pumpAndSettle();
    expect(find.text('2 جاهز للاستيراد · 1 فيه مشكلة ولن يُستورد'), findsOneWidget);

    await tester.tap(find.text('انشر المقاطع مباشرة'));
    await tester.pumpAndSettle();
    // Nothing to pick: each row's length is computed by the server.
    await tester.tap(find.text('استورد 2'));
    await tester.pumpAndSettle();

    expect(find.text('انتهى: أُضيف 2 · تُرك 1'), findsOneWidget);
    expect(backend.requests.where((r) => r.url.path == '/api/v1/admin/sources'), hasLength(1));
    final clips = backend.requests.where((r) => r.url.path == '/api/v1/admin/clips').map((r) => jsonDecode(r.body)).toList();
    expect(clips, hasLength(2));
    expect(clips[0]['startSec'], 75);
    expect(clips[0]['sourceId'], 9);
    expect(clips[0]['published'], false);
    expect(clips[0]['babIds'], [1]);
    expect(clips.map((c) => c['length']).toSet(), {null});
  });

  testWidgets('a row whose length can\'t be computed uses the pick for such rows, or says why it failed',
      (tester) async {
    Future<FakeBackend> run(WidgetTester tester, {String? pick}) async {
      final backend = FakeBackend()..on('GET /api/v1/admin/babs', [
          {'id': 1, 'slug': 'sabr', 'name': 'باب الصبر', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 0}
        ]);
      backend.routes['POST /api/v1/admin/clips'] = (r) => (jsonDecode(r.body) as Map)['length'] == null
          ? FakeBackend.json({'status': 400, 'detail': 'length unknown', 'errors': {'length': 'unknown'}}, 400)
          : FakeBackend.json({'clip': clipJson(1), 'published': true, 'babIds': [1]}, 201);
      // A new key each run: the same screen type would otherwise keep the first run's state.
      await tester.pumpWidget(wrap(ImportScreen(key: ValueKey(pick)), backend: backend, session: await signedInSession(admin: true)));
      await tester.enterText(find.byType(TextField), 'الباب\tالرابط\tالعنوان\tالمصدر\nباب الصبر\thttps://fb.watch/x/\tأولى\t\n');
      await tester.tap(find.text('معاينة'));
      await tester.pumpAndSettle();
      if (pick != null) {
        await tester.ensureVisible(find.text(pick));
        await tester.pumpAndSettle();
        await tester.tap(find.text(pick));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('استورد 1'));
      await tester.pumpAndSettle();
      return backend;
    }

    await run(tester);
    expect(find.text(fieldMessage('length')!), findsOneWidget);

    final backend = await run(tester, pick: 'فيديو طويل');
    expect(find.text('انتهى: أُضيف 1'), findsOneWidget);
    final sent = backend.requests.where((r) => r.url.path == '/api/v1/admin/clips').map((r) => jsonDecode(r.body)['length']);
    expect(sent, [null, 'long']); // computed first, then the pick
  });
}
