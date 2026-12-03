import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/core/api_exception.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/features/admin/sources_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// Admin forms: the bab and source dialogs save in place and keep the admin's input on errors
/// (P2-4), deleting a bab (P2-6), Arabic conflicts (P2-11), and the import screen's failure paths.

Map<String, dynamic> _bab(int id, String slug, String name, {int clips = 0, bool published = true}) =>
    {'id': id, 'slug': slug, 'name': name, 'description': null, 'sortOrder': 0, 'published': published, 'clipCount': clips};

/// A first screen with a button that opens [screen], so a test can see it close.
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

void main() {
  group('new bab dialog (dashboard)', () {
    Future<FakeBackend> openDialog(WidgetTester tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [_bab(1, 'tawba', 'باب التوبة')])
        ..on('GET /api/v1/admin/submissions', []);
      await tester.pumpWidget(
          wrap(const AdminDashboardScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('باب جديد'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'باب الرجاء');
      await tester.enterText(find.widgetWithText(TextFormField, 'المعرّف في الروابط'), 'tawba');
      return backend;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
    }

    testWidgets('a slug already in use is shown under the slug; fixing it saves and closes', (tester) async {
      final backend = await openDialog(tester);
      backend.fail('POST /api/v1/admin/babs', 409, detail: 'This change conflicts with existing data (duplicate value, '
          'or the row is still in use).');
      await save(tester);

      expect(find.text('هذا المعرّف مستخدم لباب آخر. اختر معرّفًا آخر.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget); // still open, input kept
      expect(find.text('باب الرجاء'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      backend.on('POST /api/v1/admin/babs', _bab(3, 'rajaa', 'باب الرجاء'), status: 201);
      await tester.enterText(find.widgetWithText(TextFormField, 'المعرّف في الروابط'), 'rajaa');
      await save(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('أُضيف باب الرجاء'), findsOneWidget);
      expect(backend.count('POST /api/v1/admin/babs'), 2);
    });

    testWidgets('field errors from the server go under their fields, others under the form', (tester) async {
      final backend = await openDialog(tester);
      backend.fail('POST /api/v1/admin/babs', 400, detail: 'name: size must be between 0 and 120',
          errors: {'name': 'size must be between 0 and 120', 'color': 'unknown'});
      await save(tester);
      expect(find.text('اكتب اسم الباب، حتى 120 حرفًا.'), findsOneWidget);
      expect(find.textContaining('تحقّق من البيانات'), findsOneWidget); // the field the form doesn't have
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a server failure is explained inside the dialog, which stays open', (tester) async {
      final backend = await openDialog(tester);
      backend.fail('POST /api/v1/admin/babs', 500);
      await save(tester);
      expect(find.text(errorMessage(const ApiException(statusCode: 500, message: ''))), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('fields stop at the server limits and show a counter near the end', (tester) async {
      await openDialog(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'ب' * 130);
      await tester.pump();
      final name = tester.widget<EditableText>(
          find.descendant(of: find.widgetWithText(TextFormField, 'الاسم'), matching: find.byType(EditableText)));
      expect(name.controller.text.length, 120);
      expect(find.text('120 / 120'), findsOneWidget);
      expect(find.text('5 / 60'), findsNothing); // the slug is far from its limit: no counter
    });
  });

  group('bab screen', () {
    Future<FakeBackend> open(WidgetTester tester, {List<Object> clips = const []}) async {
      final backend = FakeBackend()..on('GET /api/v1/admin/babs/1/clips', clips);
      await tester.pumpWidget(wrap(_opener(AdminBabScreen(bab: AdminBab.fromJson(_bab(1, 'tawba', 'باب التوبة')))),
          backend: backend, session: await signedInSession(admin: true)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> deleteIt(WidgetTester tester) async {
      await tester.tap(find.text('حذف هذا الباب'));
      await tester.pumpAndSettle();
      expect(find.text('حذف باب التوبة؟'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
      await tester.pumpAndSettle();
    }

    testWidgets('an empty bab can be deleted after confirming, and the screen closes', (tester) async {
      final backend = await open(tester);
      backend.on('DELETE /api/v1/admin/babs/1', null, status: 204);
      await deleteIt(tester);
      expect(backend.count('DELETE /api/v1/admin/babs/1'), 1);
      expect(find.text('open'), findsOneWidget); // back on the previous screen
      expect(find.text('حُذف باب التوبة'), findsOneWidget);
    });

    testWidgets('cancelling the confirmation deletes nothing', (tester) async {
      final backend = await open(tester);
      await tester.tap(find.text('حذف هذا الباب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(backend.count('DELETE /api/v1/admin/babs/1'), 0);
      expect(find.text('حذف هذا الباب'), findsOneWidget);
    });

    testWidgets('a bab that suggestions point to: told to hide it instead, in Arabic', (tester) async {
      final backend = await open(tester);
      backend.fail('DELETE /api/v1/admin/babs/1', 409,
          detail: 'This change conflicts with existing data (duplicate value, or the row is still in use).');
      await deleteIt(tester);
      expect(find.text('لا يمكن حذف هذا الباب لأن اقتراحات تشير إليه. أخفِه بدل حذفه.'), findsOneWidget);
      expect(find.text('open'), findsNothing); // still on the bab
    });

    testWidgets('clips added meanwhile: the server refuses and the list reloads', (tester) async {
      final backend = await open(tester);
      backend.fail('DELETE /api/v1/admin/babs/1', 409,
          detail: '1 clip(s) are only in this bab and would disappear from the app. Add them to another bab first.');
      backend.on('GET /api/v1/admin/babs/1/clips', [
        {'clip': clipJson(5), 'sortKey': 1, 'published': true}
      ]);
      await deleteIt(tester);
      expect(find.text(conflictMessage('1 clip(s) are only in this bab')), findsOneWidget);
      expect(find.text('مقطع 5'), findsOneWidget);
      expect(find.text('حذف هذا الباب'), findsNothing);
    });

    testWidgets('a bab with clips offers no delete', (tester) async {
      await open(tester, clips: [
        {'clip': clipJson(5), 'sortKey': 1, 'published': true}
      ]);
      expect(find.text('حذف هذا الباب'), findsNothing);
    });

    testWidgets('editing: a slug in use keeps the dialog open; a good save renames the screen', (tester) async {
      final backend = await open(tester);
      backend.fail('PUT /api/v1/admin/babs/1', 409, detail: 'This change conflicts with existing data');
      await tester.tap(find.text('تعديل الباب'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'باب التوبة النصوح');
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('هذا المعرّف مستخدم لباب آخر. اختر معرّفًا آخر.'), findsOneWidget);

      backend.on('PUT /api/v1/admin/babs/1', _bab(1, 'tawba', 'باب التوبة النصوح'));
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('باب التوبة النصوح'), findsOneWidget); // the app bar title
    });
  });

  testWidgets('source dialog: a link the server refuses is marked under it, then saving works', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/sources', [])
      ..fail('POST /api/v1/admin/sources', 400, detail: 'url: must be an http(s) link',
          errors: {'url': 'must be an http(s) link'});
    await tester.pumpWidget(wrap(const SourcesScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مصدر جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'دروس المسجد');
    await tester.enterText(find.widgetWithText(TextFormField, 'رابط القناة أو البرنامج (اختياري)'), 'https://x');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب رابطًا يبدأ بـ https://، حتى 500 حرف.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);

    backend.on('POST /api/v1/admin/sources',
        {'id': 2, 'name': 'دروس المسجد', 'url': 'https://x.org', 'imageUrl': null, 'description': null}, status: 201);
    await tester.enterText(find.widgetWithText(TextFormField, 'رابط القناة أو البرنامج (اختياري)'), 'https://x.org');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('أُضيف المصدر'), findsOneWidget);
  });

  group('import screen', () {
    const sheet = 'الباب\tالرابط\tالعنوان\nباب الصبر\thttps://youtu.be/a\tأولى\nباب الصبر\thttps://example.org/not-a-video\tثانية\n';

    testWidgets('when the abwab cannot load, the reason shows and the pasted rows stay', (tester) async {
      final backend = FakeBackend()..fail('GET /api/v1/admin/babs', 503);
      await tester.pumpWidget(wrap(const ImportScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.enterText(find.byType(TextField), sheet);
      await tester.tap(find.text('معاينة'));
      await tester.pumpAndSettle();
      expect(find.text(errorMessage(const ApiException(statusCode: 503, message: ''))), findsOneWidget);
      expect(find.text('معاينة'), findsOneWidget); // still on the paste step
      expect(find.textContaining('باب الصبر'), findsWidgets);
    });

    testWidgets('a row the server refuses says why, in Arabic, and the summary counts it', (tester) async {
      var calls = 0;
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/babs', [_bab(1, 'sabr', 'باب الصبر')]);
      backend.routes['POST /api/v1/admin/clips'] = (r) => ++calls == 1
          ? FakeBackend.json({'clip': clipJson(1), 'published': true, 'babIds': [1]}, 201)
          : FakeBackend.json({'status': 400, 'detail': 'Not a valid http(s) link', 'errors': {'url': 'Not a valid'}}, 400);
      await tester.pumpWidget(wrap(const ImportScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.enterText(find.byType(TextField), sheet);
      await tester.tap(find.text('معاينة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('استورد 2'));
      await tester.pumpAndSettle();

      expect(find.text('انتهى: أُضيف 1 · تعذّر 1'), findsOneWidget);
      expect(find.text(fieldMessage('url')!), findsOneWidget);
    });
  });
}
