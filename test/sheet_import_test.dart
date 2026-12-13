import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/admin/import/clip_import.dart';
import 'package:subul/features/admin/import/import_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// One sheet with the abwab and their clips, imported in one paste (NEXT-TASKS N24).
const _header = 'الباب\tالعنوان في الرابط\tوصف الباب\tالرابط\tالرابط السمعي\tالعنوان\tمن\tإلى\tالملخص\tالمصدر';

/// A sheet row in the template's column order.
String _row({String bab = '', String slug = '', String description = '', String link = '', String title = ''}) =>
    [bab, slug, description, link, '', title, '', '', '', ''].join('\t');

Map<String, dynamic> _babJson(int id, String slug, String name, {String? description, bool published = true}) =>
    {'id': id, 'slug': slug, 'name': name, 'description': description, 'sortOrder': id, 'published': published, 'clipCount': 0};

AdminBab _bab(int id, String slug, String name, {String? description, bool published = true}) =>
    AdminBab.fromJson(_babJson(id, slug, name, description: description, published: published));

void main() {
  group('reading the sheet', () {
    test('bab rows, then clip rows under each; the empty rows of the template are skipped', () {
      final sheet = parseImport([
        _header,
        _row(bab: 'التوبة', slug: 'tawba', description: 'للي وقع في ذنب وعايز يرجع لربنا'),
        _row(bab: 'التوبة', link: 'https://youtu.be/a', title: 'معنى التوبة'),
        _row(bab: 'التوبة'),
        _row(bab: 'التوبة'),
        _row(bab: 'الشكر', slug: 'Shukr'),
        _row(bab: 'الشكر', link: 'https://youtu.be/b', title: 'نعمة الشكر'),
        _row(bab: 'الشكر'),
      ].join('\n'));
      expect(sheet.error, isNull);
      expect(sheet.babs.map((b) => (b.line, b.name, b.slug)).toList(), [(2, 'التوبة', 'tawba'), (6, 'الشكر', 'shukr')]);
      expect(sheet.babs.first.description, 'للي وقع في ذنب وعايز يرجع لربنا');
      expect(sheet.rows.map((r) => (r.line, r.title)).toList(), [(3, 'معنى التوبة'), (7, 'نعمة الشكر')]);
      expect((sheet.readyCount, sheet.readyBabCount, sheet.problemCount), (2, 2, 0));
    });

    test('a bab row names its own problems', () {
      final sheet = parseImport([
        _header,
        _row(bab: 'الصبر', slug: 'sabr bab'),
        _row(slug: 'empty-name'),
        _row(bab: 'الصبر', description: 'مرة أخرى'),
        _row(bab: 'باب طويل', description: 'و' * 501),
      ].join('\n'));
      expect(sheet.babs.map((b) => b.ok).toList(), [false, false, false, false]);
      expect(sheet.babs[0].problems.single, contains('العنوان في الرابط'));
      expect(sheet.babs[1].problems, ['اسم الباب فارغ']);
      expect(sheet.babs[2].problems, ['الباب مكرر مع السطر 2']);
      expect(sheet.babs[3].problems, ['وصف الباب أطول من 500 حرف']);
    });

    test('a sheet of abwab only needs no title or link column', () {
      final sheet = parseImport('الباب\tالعنوان في الرابط\tوصف الباب\nالصبر\tsabr\tللي عنده ابتلاء\n');
      expect(sheet.error, isNull);
      expect(sheet.babs.single.name, 'الصبر');
      expect(sheet.rows, isEmpty);
      expect(parseImport('العنوان في الرابط\nsabr').error, contains('الباب'));
    });

    test('bab rows match existing abwab; new ones need a free address; clips follow their bab row', () {
      final sheet = parseImport([
        _header,
        _row(bab: 'التوبة', description: 'وصف جديد'), // exists: no address needed
        _row(bab: 'الشكر', slug: 'shukr'), // new
        _row(bab: 'الشكر', link: 'https://youtu.be/b', title: 'نعمة الشكر'),
        _row(bab: 'الرضا'), // only a name: skipped, not a bab row
        _row(bab: 'الرضا', description: 'بلا عنوان في الرابط'), // new, no address
        _row(bab: 'الرضا', link: 'https://youtu.be/c', title: 'الرضا بالقضاء'),
        _row(bab: 'القناعة', slug: 'sabr'), // the address of another bab
        _row(bab: 'باب مجهول', link: 'https://youtu.be/d', title: 'بلا باب'),
      ].join('\n'));
      resolveBabs(sheet, [_bab(1, 'tawba', 'التوبة', published: false), _bab(2, 'sabr', 'الصبر')]);

      final babs = {for (final b in sheet.babs) b.name: b};
      expect(babs['التوبة']!.existing?.id, 1);
      expect(babs['التوبة']!.ok, isTrue);
      expect(babs['الشكر']!.isNew, isTrue);
      expect(babs['الشكر']!.ok, isTrue);
      expect(babs['الرضا']!.problems.single, contains('اكتب عنوانه في الرابط'));
      expect(babs['القناعة']!.problems.single, contains('«الصبر»'));

      final clips = {for (final r in sheet.rows) r.title: r};
      expect(clips['نعمة الشكر']!.newBab, same(babs['الشكر']));
      expect(clips['نعمة الشكر']!.ok, isTrue);
      expect(clips['الرضا بالقضاء']!.problems.single, contains('صف الباب «الرضا»'));
      expect(clips['بلا باب']!.problems.single, contains('أضف له صفًا'));
    });
  });

  group('importing it', () {
    const paste = '$_header\n'
        'التوبة\t\tللي وقع في ذنب وعايز يرجع لربنا\t\t\t\t\t\t\t\n'
        'التوبة\t\t\thttps://youtu.be/a\t\tمعنى التوبة\t\t\t\t\n'
        'التوبة\t\t\t\t\t\t\t\t\t\n'
        'الشكر\tshukr\tللي عايز يحفظ النعمة\t\t\t\t\t\t\t\n'
        'الشكر\t\t\thttps://youtu.be/b\t\tنعمة الشكر\t\t\t\t\n';

    FakeBackend backend({int createStatus = 201}) => FakeBackend()
      ..on('GET /api/v1/admin/babs', [_babJson(1, 'tawba', 'التوبة', published: false)])
      ..on('POST /api/v1/admin/babs',
          createStatus == 201
              ? _babJson(7, 'shukr', 'الشكر', description: 'للي عايز يحفظ النعمة')
              : {'status': createStatus, 'detail': 'Slug already used'},
          status: createStatus)
      ..on('PUT /api/v1/admin/babs/1', _babJson(1, 'tawba', 'التوبة', description: 'للي وقع في ذنب وعايز يرجع لربنا'))
      ..on('POST /api/v1/admin/clips', {'clip': clipJson(1), 'published': true, 'babIds': [1]}, status: 201);

    Future<void> pasteAndPreview(WidgetTester tester, FakeBackend b) async {
      useViewport(tester, viewports['large phone 412x915']!);
      await tester.pumpWidget(wrap(const ImportScreen(), backend: b, session: await signedInSession(admin: true)));
      await tester.enterText(find.byType(TextField), paste);
      await tester.tap(find.text('معاينة'));
      await tester.pumpAndSettle();
    }

    List<Map<String, dynamic>> sent(FakeBackend b, String method, String path) => [
          for (final r in b.requests)
            if (r.method == method && r.url.path == path) jsonDecode(r.body) as Map<String, dynamic>,
        ];

    testWidgets('one paste: the new bab is created, the hidden one published and described, clips go into each',
        (tester) async {
      final b = backend();
      await pasteAndPreview(tester, b);
      expect(find.text('2 مقطع و2 باب جاهزة للاستيراد'), findsOneWidget);
      expect(find.text('انشر الأبواب والمقاطع مباشرة'), findsOneWidget);
      expect(find.textContaining('باب موجود · يُنشر · يُحدَّث وصفه'), findsOneWidget);
      await reveal(tester, find.textContaining('باب جديد (shukr) · يُنشر'));
      expect(find.textContaining('باب جديد (shukr) · يُنشر'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('استورد 4'));
      await tester.pumpAndSettle();
      expect(find.text('انتهى: أُضيف 4'), findsOneWidget);

      final created = sent(b, 'POST', '/api/v1/admin/babs').single;
      expect(created, containsPair('slug', 'shukr'));
      expect(created, containsPair('name', 'الشكر'));
      expect(created, containsPair('published', true));
      final updated = sent(b, 'PUT', '/api/v1/admin/babs/1').single;
      expect(updated, containsPair('published', true));
      expect(updated, containsPair('description', 'للي وقع في ذنب وعايز يرجع لربنا'));
      expect(updated, containsPair('slug', 'tawba')); // the rest kept as it was
      final clips = sent(b, 'POST', '/api/v1/admin/clips');
      expect(clips.map((c) => '${c['title']} → ${c['babIds']}').toList(), ['معنى التوبة → [1]', 'نعمة الشكر → [7]']);
      // Abwab before clips: a clip never goes to a bab that does not exist yet.
      final order = b.requests.map((r) => '${r.method} ${r.url.path}').where((p) => !p.startsWith('GET')).toList();
      expect(order.indexOf('POST /api/v1/admin/babs'), lessThan(order.indexOf('POST /api/v1/admin/clips')));
    });

    testWidgets('the publish switch off: the new bab stays hidden, the hidden one is not published', (tester) async {
      final b = backend();
      await pasteAndPreview(tester, b);
      await tester.tap(find.text('انشر الأبواب والمقاطع مباشرة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('يُنشر'), findsNothing);
      await tester.tap(find.text('استورد 4'));
      await tester.pumpAndSettle();
      expect(sent(b, 'POST', '/api/v1/admin/babs').single, containsPair('published', false));
      // Only its description changes; it stays hidden.
      expect(sent(b, 'PUT', '/api/v1/admin/babs/1').single, containsPair('published', false));
      expect(sent(b, 'POST', '/api/v1/admin/clips').every((c) => c['published'] == false), isTrue);
    });

    testWidgets('N28: a bab with no clips yet stays hidden even with the switch on, so home never lists it empty',
        (tester) async {
      final b = FakeBackend()
        ..on('GET /api/v1/admin/babs', [_babJson(1, 'tawba', 'التوبة', published: false)])
        ..on('POST /api/v1/admin/babs', _babJson(7, 'riyad-001', 'الإخلاص وإحضار النية'), status: 201)
        ..on('PUT /api/v1/admin/babs/1', _babJson(1, 'tawba', 'التوبة'));
      useViewport(tester, viewports['large phone 412x915']!);
      await tester.pumpWidget(wrap(const ImportScreen(), backend: b, session: await signedInSession(admin: true)));
      await tester.enterText(find.byType(TextField), [
        _header,
        _row(bab: 'التوبة', description: 'للي وقع في ذنب'), // exists, hidden, no clips anywhere
        _row(bab: 'التوبة'),
        _row(bab: 'الإخلاص وإحضار النية', slug: 'riyad-001', description: 'من رياض الصالحين · كتاب المقدمات'),
        _row(bab: 'الإخلاص وإحضار النية'),
      ].join('\n'));
      await tester.tap(find.text('معاينة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('باب موجود · مخفي حتى تُضاف مقاطعه'), findsOneWidget);
      await reveal(tester, find.textContaining('باب جديد (riyad-001) · مخفي حتى تُضاف مقاطعه'));
      expect(find.textContaining('يُنشر'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('استورد 2'));
      await tester.pumpAndSettle();
      expect(sent(b, 'POST', '/api/v1/admin/babs').single, containsPair('published', false));
      // Only its description changes; it stays hidden until it has clips.
      expect(sent(b, 'PUT', '/api/v1/admin/babs/1').single, containsPair('published', false));
    });

    testWidgets('the new bab could not be created: its clips say so and are not sent; the others go in',
        (tester) async {
      final b = backend(createStatus: 409);
      await pasteAndPreview(tester, b);
      await tester.tap(find.text('استورد 4'));
      await tester.pumpAndSettle();
      expect(find.textContaining('تعذّر 2'), findsOneWidget); // the bab and its clip
      expect(find.textContaining('لم يُنشأ الباب «الشكر»'), findsOneWidget);
      expect(sent(b, 'POST', '/api/v1/admin/clips').map((c) => c['babIds']).toList(), [
        [1],
      ]);
    });
  });
}
