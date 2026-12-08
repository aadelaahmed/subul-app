// NEXT-TASKS N8 (Adel, 8 Dec): the admin searches abwab and clips from the dashboard; hidden ones are found too, marked
// «مخفي». A bab opens the admin bab, a clip its editor.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/admin_search_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';

import 'helpers.dart';

Map<String, dynamic> _bab(int id, String name, {bool published = true, int clips = 0}) =>
    {'id': id, 'slug': 'bab-$id', 'name': name, 'description': null, 'sortOrder': 0, 'published': published, 'clipCount': clips};

Map<String, dynamic> _hit(int id, String title, {bool published = true, List<Map<String, dynamic>> babs = const []}) =>
    {'clip': {...clipJson(id), 'title': title}, 'published': published, 'babs': babs};

Map<String, dynamic> _result(String q,
        {List<Map<String, dynamic>> abwab = const [], List<Map<String, dynamic>> clips = const [], int? clipsTotal}) =>
    {'query': q, 'abwab': abwab, 'abwabTotal': abwab.length, 'clips': clips, 'clipsTotal': clipsTotal ?? clips.length};

Future<void> _openSearch(WidgetTester tester, FakeBackend backend) async {
  await tester.pumpWidget(wrap(const AdminSearchScreen(), backend: backend, session: await signedInSession(admin: true)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 400)); // the debounce
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the dashboard opens the search', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [_bab(1, 'التوبة')])
      ..on('GET /api/v1/admin/submissions', []);
    await tester.pumpWidget(
        wrap(const AdminDashboardScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();

    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(tester.getSemantics(find.text('ابحث في الأبواب والمقاطع')),
        isSemantics(label: 'بحث في الأبواب والمقاطع', isButton: true), reason: 'read as one button');
    semantics.dispose();
    await tester.tap(find.text('ابحث في الأبواب والمقاطع'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminSearchScreen), findsOneWidget);
    expect(find.text(AdminSearchScreen.hint), findsOneWidget);
  });

  testWidgets('one letter waits; two search, and hidden ones are marked', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/search', _result('صبر', abwab: [
        _bab(2, 'الصبر', published: false, clips: 6),
      ], clips: [
        _hit(12, 'الصبر الجميل', published: false, babs: [{'id': 2, 'name': 'الصبر', 'published': false}]),
        _hit(13, 'عن الحياة', babs: [{'id': 1, 'name': 'التوبة', 'published': true}, {'id': 2, 'name': 'الصبر', 'published': false}]),
      ], clipsTotal: 35));
    await _openSearch(tester, backend);

    await _type(tester, 'ص');
    expect(backend.count('GET /api/v1/admin/search'), 0);
    expect(find.text(AdminSearchScreen.hint), findsOneWidget);

    await _type(tester, 'صبر');
    expect(backend.count('GET /api/v1/admin/search'), 1);
    expect(backend.requests.last.url.queryParameters['q'], 'صبر');
    expect(find.text('الأبواب · 1'), findsOneWidget);
    expect(find.text('6 مقاطع · مخفي'), findsOneWidget);
    expect(find.text('المقاطع · 35'), findsOneWidget);
    expect(find.text('يظهر أول 2'), findsOneWidget);
    await reveal(tester, find.text('عن الحياة'));
    expect(find.text('التوبة، الصبر'), findsOneWidget);
    expect(find.text('مخفي'), findsOneWidget, reason: 'only the hidden clip carries the pill');
  });

  testWidgets('only the latest search is shown, and the clear button starts over', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/admin/search', _result('توبة', clips: [_hit(5, 'معنى التوبة')]));
    await _openSearch(tester, backend);
    await tester.enterText(find.byType(TextField), 'تو');
    await tester.pump(const Duration(milliseconds: 100));
    await _type(tester, 'توبة'); // typed on before the first wait ended: one search
    expect(backend.count('GET /api/v1/admin/search'), 1);
    expect(find.text('معنى التوبة'), findsOneWidget);

    await tester.tap(find.byTooltip('امسح'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('معنى التوبة'), findsNothing);
    expect(find.text(AdminSearchScreen.hint), findsOneWidget);
  });

  testWidgets('nothing found says so', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/admin/search', _result('زززز'));
    await _openSearch(tester, backend);
    await _type(tester, 'زززز');
    expect(find.text('لا شيء يطابق «زززز».'), findsOneWidget);
  });

  testWidgets('an error offers a retry that searches again', (tester) async {
    final backend = FakeBackend()..fail('GET /api/v1/admin/search', 500);
    await _openSearch(tester, backend);
    await _type(tester, 'صبر');
    expect(find.textContaining('حدث خطأ في الخادم'), findsOneWidget);

    backend.on('GET /api/v1/admin/search', _result('صبر', clips: [_hit(12, 'الصبر الجميل')]));
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(backend.count('GET /api/v1/admin/search'), 2);
    expect(find.text('الصبر الجميل'), findsOneWidget);
  });

  testWidgets('a bab opens the admin bab; coming back searches again', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/search', _result('صبر', abwab: [_bab(2, 'الصبر', clips: 0)]))
      ..on('GET /api/v1/admin/babs/2/clips', []);
    await _openSearch(tester, backend);
    await _type(tester, 'صبر');
    await tester.tap(find.text('الصبر'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminBabScreen), findsOneWidget);

    Navigator.of(tester.element(find.byType(AdminBabScreen))).pop();
    await tester.pumpAndSettle();
    expect(backend.count('GET /api/v1/admin/search'), 2);
  });

  testWidgets('a clip opens its editor', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/search', _result('توبة', clips: [_hit(9, 'معنى التوبة', babs: [{'id': 1, 'name': 'التوبة', 'published': true}])]))
      ..on('GET /api/v1/admin/babs', [_bab(1, 'التوبة')])
      ..on('GET /api/v1/sources', [])
      ..on('GET /api/v1/admin/clips/9', {'clip': {...clipJson(9), 'title': 'معنى التوبة'}, 'published': true, 'babIds': [1]});
    await _openSearch(tester, backend);
    await _type(tester, 'توبة');
    await tester.tap(find.text('معنى التوبة'));
    await tester.pumpAndSettle();
    expect(find.byType(ClipEditorScreen), findsOneWidget);
  });

  for (final (name, size) in [('small phone', viewports['small phone 320x568']!), ('landscape', viewports['landscape 1024x600']!)]) {
    testWidgets('results fit the $name at 200% text with the keyboard up', (tester) async {
      useViewport(tester, size, keyboard: 260);
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/search', _result('صبر', abwab: [
          _bab(2, 'الرجاء وحسن الظن بالله', published: false, clips: 12),
        ], clips: [
          _hit(12, 'لماذا نفتر بعد البداية القوية؟ وكيف نعود', published: false,
              babs: [{'id': 2, 'name': 'الرجاء وحسن الظن بالله', 'published': false}]),
        ], clipsTotal: 40));
      await tester.pumpWidget(wrap(const AdminSearchScreen(),
          backend: backend, session: await signedInSession(admin: true), textScale: 2.0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _type(tester, 'صبر');
      expect(tester.takeException(), isNull);
      await reveal(tester, find.text('لماذا نفتر بعد البداية القوية؟ وكيف نعود'));
      expect(tester.takeException(), isNull);
    });
  }
}
