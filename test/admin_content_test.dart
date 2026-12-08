import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/features/admin/admin_bab_screen.dart';
import 'package:subul/features/admin/dashboard_screen.dart';
import 'package:subul/features/admin/clip_editor_screen.dart';
import 'package:subul/features/admin/sources_screen.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

Map<String, dynamic> adminBabJson(int id, String slug, String name, {bool published = false, int clips = 0}) =>
    {'id': id, 'slug': slug, 'name': name, 'description': null, 'sortOrder': 0, 'published': published, 'clipCount': clips};

/// A home screen with one button that opens [screen], so the screen can pop back.
Widget opener(Widget screen) => Builder(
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
  testWidgets('dashboard: totals, abwab, and a new bab (a bad slug is caught before sending)', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [
        adminBabJson(1, 'tawba', 'باب التوبة', published: true, clips: 3),
        adminBabJson(2, 'sabr', 'باب الصبر'),
      ])
      ..on('GET /api/v1/admin/submissions', [
        {'videoKey': 'youtube:x', 'count': 2, 'earliestExpiresAt': null, 'existingClips': [], 'items': []},
      ])
      ..on('POST /api/v1/admin/babs', adminBabJson(3, 'rajaa', 'باب الرجاء'), status: 201);
    await tester.pumpWidget(
        wrap(const AdminDashboardScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();

    expect(find.text('1 / 2'), findsOneWidget); // published abwab
    expect(find.text('3'), findsOneWidget); // published clips
    expect(find.text('2'), findsOneWidget); // waiting suggestions
    expect(find.text('منشور'), findsOneWidget);
    expect(find.text('مخفي'), findsOneWidget);

    await tester.tap(find.text('باب جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'باب الرجاء');
    await tester.enterText(find.widgetWithText(TextFormField, 'المعرّف في الروابط'), 'Rajaa Bab');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('حروف إنجليزية صغيرة'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);

    await tester.enterText(find.widgetWithText(TextFormField, 'المعرّف في الروابط'), 'rajaa');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final post = backend.requests.singleWhere((r) => r.method == 'POST');
    expect(jsonDecode(post.body),
        {'slug': 'rajaa', 'name': 'باب الرجاء', 'description': null, 'sortOrder': 0, 'published': false});
    expect(find.text('أُضيف باب الرجاء'), findsOneWidget);
  });

  testWidgets('dashboard on a wide screen shows the selected bab and its items side by side', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBabJson(1, 'tawba', 'باب التوبة', published: true, clips: 2)])
      ..on('GET /api/v1/admin/submissions', [])
      ..on('GET /api/v1/admin/babs/1/clips', [
        {'clip': clipJson(10, start: 90), 'sortKey': 1000, 'published': true},
        {'clip': clipJson(11, start: 125, end: 300), 'sortKey': 2000, 'published': false},
      ]);
    await tester.pumpWidget(
        wrap(const AdminDashboardScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();

    expect(find.text('مقطع 10'), findsOneWidget);
    expect(find.text('مقطع 11'), findsOneWidget);
    expect(find.text('2:05 – 5:00 · مخفي'), findsOneWidget);
    expect(find.text('أضف مقطعًا'), findsOneWidget);
  });

  testWidgets('admin publishes a hidden bab with the switch', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs/2/clips', [])
      ..on('PUT /api/v1/admin/babs/2', adminBabJson(2, 'sabr', 'باب الصبر', published: true));
    final bab = AdminBab.fromJson(adminBabJson(2, 'sabr', 'باب الصبر'));
    await tester.pumpWidget(wrap(AdminBabScreen(bab: bab), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.text('مخفي عن المستخدمين'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    final put = backend.requests.singleWhere((r) => r.method == 'PUT');
    expect(jsonDecode(put.body)['published'], true);
    expect(find.text('يظهر للمستخدمين'), findsOneWidget);
  });

  testWidgets('admin adds a clip: paste a link, fetch it, title it, save', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBabJson(1, 'tawba', 'باب التوبة', published: true)])
      ..on('GET /api/v1/sources', [])
      ..on('POST /api/v1/admin/videos/resolve', {
        'video': {
          'id': 5, 'platform': 'youtube', 'externalId': 'dQw4w9WgXcQ', 'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          'title': 'حلقة عن التوبة', 'channelTitle': null, 'durationSec': 3600, 'thumbnailUrl': null, 'sourceId': null,
          'fetchedAt': '2026-12-02T18:00:00Z',
        },
        'startSecInLink': 90,
      })
      ..on('POST /api/v1/admin/clips', {
        'clip': {
          'id': 9, 'title': 'معنى التوبة', 'summary': null, 'startSec': 90, 'endSec': null,
          'openUrl': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=90s',
          'video': {'id': 5, 'platform': 'youtube'}, 'source': null,
        },
        'published': true,
        'babIds': [1],
      }, status: 201);
    await tester.pumpWidget(wrap(opener(const ClipEditorScreen(babId: 1)), backend: backend,
        session: await signedInSession(admin: true)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ?t=90');
    await tester.tap(find.text('جلب'));
    await tester.pumpAndSettle();
    // The link's title fills the empty title field (doc 39), and shows on the link's card.
    expect(find.text('حلقة عن التوبة'), findsNWidgets(2));
    expect(tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'عنوان المقطع')).controller!.text,
        'حلقة عن التوبة');
    expect(find.text('1:30'), findsOneWidget); // start taken from the link

    await tester.enterText(find.widgetWithText(TextFormField, 'عنوان المقطع'), 'معنى التوبة');
    await reveal(tester, find.text('أضف المقطع'));
    await tester.tap(find.text('أضف المقطع'));
    await tester.pumpAndSettle();

    final post = backend.requests.singleWhere((r) => r.url.path == '/api/v1/admin/clips');
    final body = jsonDecode(post.body) as Map<String, dynamic>;
    expect(body['url'], 'https://youtu.be/dQw4w9WgXcQ?t=90');
    expect(body['startSec'], 90);
    expect(body['title'], 'معنى التوبة');
    expect(body['babIds'], [1]);
    expect(body['published'], true);
    expect(body['length'], isNull); // not picked: the server computes it
    expect(find.text('open'), findsOneWidget); // back on the previous screen
  });

  testWidgets('a time past the end of the video is refused', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBabJson(1, 'tawba', 'باب التوبة')])
      ..on('GET /api/v1/admin/clips/9', {
        'clip': {
          'id': 9, 'title': 'معنى التوبة', 'summary': null, 'startSec': 90, 'endSec': null, 'openUrl': 'u',
          'video': {'id': 5, 'platform': 'youtube', 'durationSec': 600}, 'source': null,
        },
        'published': true,
        'babIds': [1],
      });
    await tester.pumpWidget(wrap(opener(const ClipEditorScreen(clipId: 9)), backend: backend,
        session: await signedInSession(admin: true)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('1:30'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'إلى (اختياري)'), '12:00');
    await reveal(tester, find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('الفيديو مدته 10:00 فقط'));
    expect(find.text('الفيديو مدته 10:00 فقط'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'PUT'), isEmpty);
  });

  testWidgets('a field the server rejects is shown under it; one without an input in a snackbar', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/admin/babs', [adminBabJson(1, 'tawba', 'باب التوبة')])
      ..on('GET /api/v1/admin/clips/9', {
        'clip': {
          'id': 9, 'title': 'معنى التوبة', 'summary': null, 'startSec': 90, 'endSec': null, 'openUrl': 'u',
          'video': {'id': 5, 'platform': 'youtube'}, 'source': null, // no known length: only the server can check
        },
        'published': true,
        'babIds': [1],
      })
      ..on('PUT /api/v1/admin/clips/9', {
        'status': 400,
        'detail': 'The clip runs past the end of the video (600s long)',
        'errors': {'endSec': 'The clip runs past the end of the video (600s long)', 'babIds': 'Unknown bab id in [1]'},
      }, status: 400);
    await tester.pumpWidget(wrap(opener(const ClipEditorScreen(clipId: 9)), backend: backend,
        session: await signedInSession(admin: true)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'إلى (اختياري)'), '12:00');
    await reveal(tester, find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(backend.requests.where((r) => r.method == 'PUT'), hasLength(1));
    expect(find.text(fieldMessage('babIds')!), findsOneWidget); // in the snackbar
    await reveal(tester, find.text(fieldMessage('endSec')!));
    expect(find.text(fieldMessage('endSec')!), findsOneWidget); // under the end-time field
    expect(find.text('open'), findsNothing); // still on the editor
  });

  testWidgets('admin adds a source; a bad link is caught before sending', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/sources', [
        {'id': 1, 'name': 'بودكاست وعي', 'url': 'https://www.youtube.com/@waey', 'imageUrl': null, 'description': null},
      ])
      ..on('POST /api/v1/admin/sources',
          {'id': 2, 'name': 'دروس المسجد', 'url': null, 'imageUrl': null, 'description': 'دروس أسبوعية'}, status: 201);
    await tester.pumpWidget(wrap(const SourcesScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.text('بودكاست وعي'), findsOneWidget);

    await tester.tap(find.text('مصدر جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'الاسم'), 'دروس المسجد');
    await tester.enterText(find.widgetWithText(TextFormField, 'رابط القناة أو البرنامج (اختياري)'), 'not a link');
    await tester.enterText(find.widgetWithText(TextFormField, 'وصف قصير (اختياري)'), 'دروس أسبوعية');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب رابطًا يبدأ بـ https://'), findsOneWidget);
    expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);

    await tester.enterText(find.widgetWithText(TextFormField, 'رابط القناة أو البرنامج (اختياري)'), '');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final post = backend.requests.singleWhere((r) => r.method == 'POST');
    expect(jsonDecode(post.body), {'name': 'دروس المسجد', 'url': null, 'imageUrl': null, 'description': 'دروس أسبوعية'});
    expect(find.text('أُضيف المصدر'), findsOneWidget);
  });

  testWidgets('deleting a source asks first', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/sources', [
        {'id': 1, 'name': 'بودكاست وعي', 'url': null, 'imageUrl': null, 'description': null},
      ])
      ..on('DELETE /api/v1/admin/sources/1', null, status: 204);
    await tester.pumpWidget(wrap(const SourcesScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف بودكاست وعي'));
    await tester.pumpAndSettle();
    expect(find.text('حذف بودكاست وعي؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    expect(backend.requests.where((r) => r.method == 'DELETE').single.url.path, '/api/v1/admin/sources/1');
  });
}
