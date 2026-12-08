import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/bab/bab_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

/// The admin's show/hide switch for one clip: on the bab's admin screen and on the clip screen.
void main() {
  Map<String, dynamic> ranked(int id, {bool published = true}) =>
      {'clip': clipJson(id), 'sortKey': id, 'published': published};
  Map<String, dynamic> adminClip(int id, {required bool published}) =>
      {'clip': clipJson(id), 'published': published, 'babIds': [1]};
  final adminBab = AdminBab.fromJson(
      {'id': 1, 'slug': 'tawba', 'name': 'باب التوبة', 'description': null, 'sortOrder': 0, 'published': true, 'clipCount': 2});
  final bab = Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 2));

  Finder switchOf(String title) =>
      find.descendant(of: find.widgetWithText(Card, title), matching: find.byType(Switch));
  bool switchValue(WidgetTester tester, String title) => tester.widget<Switch>(switchOf(title)).value;

  group('admin bab screen', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()..on('GET /api/v1/admin/babs/1/clips', [ranked(5), ranked(6, published: false)]);
      await tester.pumpWidget(
          wrap(AdminBabScreen(bab: adminBab), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      return backend;
    }

    testWidgets('each clip has a switch that shows whether users see it', (tester) async {
      await open(tester);
      expect(switchValue(tester, 'مقطع 5'), isTrue);
      expect(switchValue(tester, 'مقطع 6'), isFalse);
      expect(find.text('من 0:00 · مخفي'), findsOneWidget);
    });

    testWidgets('turning a switch off hides the clip, and on shows it again', (tester) async {
      final backend = await open(tester);
      backend.on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: false));
      backend.on('PUT /api/v1/admin/clips/6/published', adminClip(6, published: true));

      await tester.tap(switchOf('مقطع 5'));
      await tester.pumpAndSettle();
      final hide = backend.requests.lastWhere((r) => r.method == 'PUT');
      expect(hide.url.path, '/api/v1/admin/clips/5/published');
      expect(jsonDecode(hide.body), {'published': false});
      expect(switchValue(tester, 'مقطع 5'), isFalse);
      expect(find.text('أُخفي المقطع عن المستخدمين.'), findsOneWidget);
      expect(find.text('من 0:00 · مخفي'), findsNWidgets(2));

      // The message would cover the next row's switch: it goes, as the person would wait for it.
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.ensureVisible(switchOf('مقطع 6'));
      await tester.pumpAndSettle();
      await tester.tap(switchOf('مقطع 6'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body), {'published': true});
      expect(switchValue(tester, 'مقطع 6'), isTrue);
      expect(find.text('المقطع ظاهر للمستخدمين الآن.'), findsOneWidget);
      // Nothing else was sent: no full edit, no reload of the order.
      expect(backend.requests.where((r) => r.method == 'PUT').length, 2);
    });

    testWidgets('when the server refuses, the switch goes back and says why', (tester) async {
      final backend = await open(tester);
      backend.fail('PUT /api/v1/admin/clips/5/published', 404, detail: 'Clip 5 not found');

      await tester.tap(switchOf('مقطع 5'));
      await tester.pumpAndSettle();
      expect(switchValue(tester, 'مقطع 5'), isTrue);
      expect(find.text('لم يعد هذا المحتوى متاحًا.'), findsOneWidget);
    });

    testWidgets('the switch is locked while its change is on the way', (tester) async {
      final backend = await open(tester);
      backend.on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: false));
      backend.hold = Completer<void>();

      await tester.tap(switchOf('مقطع 5'));
      await tester.pump();
      expect(tester.widget<Switch>(switchOf('مقطع 5')).onChanged, isNull);
      expect(tester.widget<Switch>(switchOf('مقطع 6')).onChanged, isNotNull);

      backend.hold!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(switchOf('مقطع 5')).onChanged, isNotNull);
    });
  });

  group('clip screen', () {
    Future<FakeBackend> open(WidgetTester tester, {required bool admin}) async {
      final backend = FakeBackend()
        ..on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: false));
      await tester.pumpWidget(wrap(ClipScreen(bab: bab, clips: [Clip.fromJson(clipJson(5))], index: 0),
          backend: backend, session: await signedInSession(admin: admin)));
      await tester.pumpAndSettle();
      return backend;
    }

    testWidgets('users see no show/hide button', (tester) async {
      await open(tester, admin: false);
      expect(find.byTooltip('إخفاء المقطع عن المستخدمين'), findsNothing);
      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
    });

    testWidgets('an admin hides the clip, sees it marked, and can undo', (tester) async {
      final backend = await open(tester, admin: true);

      await tester.tap(find.byTooltip('إخفاء المقطع عن المستخدمين'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.single.body), {'published': false});
      expect(find.text('هذا المقطع مخفي عن المستخدمين. تراه لأنك مشرف.'), findsOneWidget);
      expect(find.byTooltip('إظهار المقطع للمستخدمين'), findsOneWidget);
      expect(find.text('أُخفي المقطع عن المستخدمين.'), findsOneWidget);

      backend.on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: true));
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body), {'published': true});
      expect(find.text('هذا المقطع مخفي عن المستخدمين. تراه لأنك مشرف.'), findsNothing);
      expect(find.byTooltip('إخفاء المقطع عن المستخدمين'), findsOneWidget);
    });

    testWidgets('the banner shows the clip again', (tester) async {
      final backend = await open(tester, admin: true);
      await tester.tap(find.byTooltip('إخفاء المقطع عن المستخدمين'));
      await tester.pumpAndSettle();

      backend.on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: true));
      await tester.tap(find.text('إظهاره للمستخدمين'));
      await tester.pumpAndSettle();
      expect(jsonDecode(backend.requests.last.body), {'published': true});
      expect(find.text('المقطع ظاهر للمستخدمين الآن.'), findsOneWidget);
      expect(find.text('إظهاره للمستخدمين'), findsNothing);
    });

    testWidgets('a refused change leaves the clip as it was', (tester) async {
      final backend = await open(tester, admin: true);
      backend.fail('PUT /api/v1/admin/clips/5/published', 403, detail: 'Forbidden');

      await tester.tap(find.byTooltip('إخفاء المقطع عن المستخدمين'));
      await tester.pumpAndSettle();
      expect(find.text('هذه الصفحة للمشرفين فقط.'), findsOneWidget);
      expect(find.text('هذا المقطع مخفي عن المستخدمين. تراه لأنك مشرف.'), findsNothing);
    });
  });

  testWidgets('back in the bab, a clip the admin just hid is faded and marked', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/babs/tawba/clips', {
        'bab': babJson(1, 'tawba', 'باب التوبة', clips: 2),
        'items': [clipJson(5), clipJson(6)],
        'nextCursor': null,
      })
      ..on('PUT /api/v1/admin/clips/5/published', adminClip(5, published: false));
    await tester.pumpWidget(wrap(BabScreen(bab: bab), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.textContaining('مخفي عن المستخدمين'), findsNothing);

    await tester.tap(find.text('مقطع 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إخفاء المقطع عن المستخدمين'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(ClipScreen))).pop();
    await tester.pumpAndSettle();

    final faded = find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0.6);
    expect(find.text('مخفي عن المستخدمين · يبدأ عند 0:00'), findsOneWidget);
    expect(find.ancestor(of: find.text('مقطع 5'), matching: faded), findsOneWidget);
    expect(find.ancestor(of: find.text('مقطع 6'), matching: faded), findsNothing);
  });
}
