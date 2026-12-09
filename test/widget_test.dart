import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/admin_api.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/appearance.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/common/messages.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/admin/review_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/main.dart';
import 'package:subul/models/models.dart';

import 'helpers.dart';

void main() {
  testWidgets('home lists the published abwab with their clip counts', (tester) async {
    final backend = FakeBackend()
      ..on('GET /api/v1/babs', [
        babJson(1, 'tawba', 'باب التوبة', clips: 4, description: 'للرجوع إلى الله'),
        babJson(2, 'sabr', 'باب الصبر'),
      ]);
    await tester.pumpWidget(wrap(const HomeShell(), backend: backend));
    await tester.pumpAndSettle();

    expect(find.text('باب التوبة'), findsOneWidget);
    expect(find.text('باب الصبر'), findsOneWidget);
    expect(find.text('4 مقاطع'), findsOneWidget);
    expect(find.text('لا مقاطع بعد'), findsOneWidget);
  });

  testWidgets('the real app widget starts on the home tab', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
    final session = Session(store: MemoryTokenStore());
    final client = ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client);
    await tester.pumpWidget(SubulApp(session: session, api: SubulApi(client), admin: AdminApi(client), google: FakeGoogle(available: false)));
    await tester.pumpAndSettle();
    expect(find.text('باب التوبة'), findsOneWidget);
    expect(find.text('الأبواب'), findsOneWidget); // bottom tab
  });

  testWidgets('the real app opens in the saved look, and the home button and the status bar follow it', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
    final client = ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client);
    final store = MemoryTokenStore();
    await store.write(Appearance.storeKey, 'dark');
    final appearance = Appearance(store: store);
    await appearance.load();
    await tester.pumpWidget(SubulApp(
        session: Session(store: MemoryTokenStore()),
        api: SubulApi(client),
        admin: AdminApi(client),
        google: FakeGoogle(available: false),
        appearance: appearance));
    await tester.pumpAndSettle();

    Brightness shown() => Theme.of(tester.element(find.text('باب التوبة'))).brightness;
    SystemUiOverlayStyle statusBar() =>
        tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first).value;
    expect(shown(), Brightness.dark);
    expect(statusBar(), SystemUiOverlayStyle.light, reason: 'light icons on the dark background');

    await tester.tap(find.byTooltip('الوضع الفاتح'));
    await tester.pumpAndSettle();
    expect(shown(), Brightness.light);
    expect(statusBar(), SystemUiOverlayStyle.dark);
    expect(await store.read(Appearance.storeKey), 'light');
  });

  testWidgets('the حسابي tab opens the account tab', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
    await tester.pumpWidget(wrap(const HomeShell(), backend: backend));
    await tester.pumpAndSettle();
    expect(find.text('سجّل الدخول لتقترح مقاطع'), findsNothing);
    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('سجّل الدخول لتقترح مقاطع'), findsOneWidget);
  });

  testWidgets('deleting the account asks first, then signs out', (tester) async {
    final backend = FakeBackend()..on('DELETE /api/v1/me', null, status: 204);
    final google = FakeGoogle();
    await tester.pumpWidget(
        wrap(const Scaffold(body: AccountScreen()), backend: backend, session: await signedInSession(), google: google));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('حذف الحساب'));
    await tester.tap(find.text('حذف الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(backend.requests, isEmpty);

    await tester.tap(find.text('حذف الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذف حسابي'));
    await tester.pumpAndSettle();
    expect(backend.requests.single.method, 'DELETE');
    expect(backend.requests.single.url.path, '/api/v1/me');
    expect(google.signOuts, 1);
    expect(find.text('سجّل الدخول لتقترح مقاطع'), findsOneWidget);
    expect(find.text('حُذف حسابك.'), findsOneWidget);
  });

  group('clip screen "next"', () {
    final bab = Bab.fromJson(babJson(1, 'tawba', 'باب التوبة', clips: 2));

    Future<void> tapNext(WidgetTester tester) async {
      await reveal(tester, find.text('المقطع التالي'));
      await tester.tap(find.text('المقطع التالي'));
      await tester.pumpAndSettle();
    }

    testWidgets('loads the bab\'s next page when the loaded clips run out', (tester) async {
      final clips = [Clip.fromJson(clipJson(1))];
      var calls = 0;
      await tester.pumpWidget(wrap(
          ClipScreen(bab: bab, clips: clips, index: 0, loadMore: () async {
            calls++;
            clips.add(Clip.fromJson(clipJson(2)));
          }),
          backend: FakeBackend()));
      await tester.pumpAndSettle();
      expect(find.text('باب التوبة · 1 من 2'), findsOneWidget);
      await tapNext(tester);
      expect(calls, 1);
      expect(find.text('مقطع 2'), findsOneWidget);
      expect(find.text('باب التوبة · 2 من 2'), findsOneWidget);
    });

    testWidgets('says so at the last clip', (tester) async {
      await tester.pumpWidget(wrap(
          ClipScreen(bab: bab, clips: [Clip.fromJson(clipJson(1))], index: 0, loadMore: () async {}),
          backend: FakeBackend()));
      await tester.pumpAndSettle();
      await tapNext(tester);
      expect(find.text('هذا آخر مقطع في الباب.'), findsOneWidget);
    });
  });

  testWidgets('an unreachable server shows the reason in Arabic and a retry button', (tester) async {
    final failing = MockClient((_) async => throw http.ClientException('Connection refused'));
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: failing);
    await tester.pumpWidget(SubulApp(session: Session(store: MemoryTokenStore()), api: SubulApi(api), admin: AdminApi(api), google: FakeGoogle(available: false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر الاتصال بالخادم'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('opening a bab loads its clips page by page', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة', clips: 2)]);
    backend.routes['GET /api/v1/babs/tawba/clips'] = (r) {
      final second = r.url.queryParameters['cursor'] == 'NEXT';
      return FakeBackend.json({
        'bab': babJson(1, 'tawba', 'باب التوبة', clips: 2),
        'items': [clipJson(second ? 2 : 1, start: second ? 125 : 90, source: 'برنامج')],
        'nextCursor': second ? null : 'NEXT',
      }, 200);
    };
    await tester.pumpWidget(wrap(const HomeShell(), backend: backend));
    await tester.pumpAndSettle();
    await tester.tap(find.text('باب التوبة'));
    await tester.pumpAndSettle();

    expect(find.text('مقطع 1'), findsOneWidget);
    expect(find.text('مقطع 2'), findsOneWidget);
    expect(find.text('برنامج · يبدأ عند 2:05'), findsOneWidget);
    expect(backend.requests.where((r) => r.url.path.endsWith('/clips')).length, 2);
  });

  testWidgets('suggesting needs an account', (tester) async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
    await tester.pumpWidget(wrap(const SuggestScreen(initialBabId: 1), backend: backend));
    await tester.pumpAndSettle();
    expect(find.text('سجّل الدخول لتقترح مقاطع'), findsOneWidget);
    expect(find.text('أرسل الاقتراح'), findsNothing);
    expect(find.text('العنكبوت: 69'), findsOneWidget);
  });

  group('suggest form', () {
    Future<FakeBackend> open(WidgetTester tester) async {
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      await tester.pumpWidget(
          wrap(const SuggestScreen(initialBabId: 1), backend: backend, session: await signedInSession()));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> fill(WidgetTester tester, {required String reason, String from = ''}) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ');
      await tester.enterText(find.widgetWithText(TextFormField, 'من (اختياري)'), from);
      await tester.enterText(find.widgetWithText(TextFormField, 'لماذا يناسب هذا الباب؟ (اختياري)'), reason);
      await tester.ensureVisible(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أرسل الاقتراح'));
      await tester.pumpAndSettle();
    }

    testWidgets('checks the times before sending; a short reason is fine', (tester) async {
      final backend = await open(tester);
      await fill(tester, reason: 'قصير', from: '1:75');
      expect(find.text(fieldMessage('reason')!), findsNothing);
      expect(find.text('اكتب الوقت هكذا: 41:05'), findsOneWidget);
      // The send button is at the bottom; the form scrolls back up to the bad time.
      expect(find.text('اكتب الوقت هكذا: 41:05').hitTestable(), findsOneWidget);
      expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('shows a field the server rejected next to that field', (tester) async {
      final backend = await open(tester);
      backend.on('POST /api/v1/submissions', {
        'status': 400,
        'detail': 'url: Not a valid http(s) link',
        'errors': {'url': 'Not a valid http(s) link'},
      }, status: 400);
      await fill(tester, reason: 'هذا الجزء يشرح التوبة بوضوح شديد');
      expect(find.text(fieldMessage('url')!), findsOneWidget);
      // The send button is at the bottom; the form scrolls back up so the user sees the problem.
      expect(find.text(fieldMessage('url')!).hitTestable(), findsOneWidget);
    });

    testWidgets('the reason is optional: none is sent as null', (tester) async {
      final backend = await open(tester);
      backend.on('POST /api/v1/submissions', {
        'id': 9, 'url': 'https://youtu.be/dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب التوبة', 'startSec': null,
        'endSec': null, 'reason': null, 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
        'expiresAt': '2026-12-09T18:00:00Z', 'reviewNote': null, 'clipId': null,
      });
      await fill(tester, reason: '   ');
      final post = backend.requests.singleWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body)['reason'], isNull);
      expect(find.text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.'), findsOneWidget);
    });

    testWidgets('the user is never asked how long the clip is', (tester) async {
      await open(tester);
      expect(find.text('نوع المقطع'), findsNothing);
      expect(find.text('فيديو طويل'), findsNothing);
    });

    testWidgets('says when the link already has a start time', (tester) async {
      await open(tester);
      // No list of sites up front (N17): only what the link holds.
      expect(find.textContaining('من يوتيوب أو'), findsNothing);
      expect(find.text('وقت البداية في الرابط (t=) نستخدمه تلقائيًا'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'رابط الفيديو'), 'https://youtu.be/dQw4w9WgXcQ?t=2465');
      await tester.pump();
      expect(find.text('✓ يوتيوب · وجدنا وقت البداية في الرابط: 41:05'), findsOneWidget);
      await reveal(tester, find.text('يمكنك إرسال 20 اقتراحًا في اليوم'));
      expect(find.text('يمكنك إرسال 20 اقتراحًا في اليوم'), findsOneWidget);
    });

    testWidgets('sends the fields the backend expects', (tester) async {
      final backend = await open(tester);
      backend.on('POST /api/v1/submissions', {
        'id': 9, 'url': 'https://youtu.be/dQw4w9WgXcQ', 'babId': 1, 'babName': 'باب التوبة', 'startSec': 90,
        'endSec': null, 'reason': 'r', 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
        'expiresAt': '2026-12-09T18:00:00Z', 'reviewNote': null, 'clipId': null,
      });
      await fill(tester, reason: 'هذا الجزء يشرح التوبة بوضوح شديد', from: '1:30');
      final post = backend.requests.singleWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body),
          {'url': 'https://youtu.be/dQw4w9WgXcQ', 'audioUrl': null, 'babId': 1, 'reason': 'هذا الجزء يشرح التوبة بوضوح شديد', 'title': null, 'startSec': 90, 'endSec': null});
      expect(post.headers['Authorization'], 'Bearer token');
      expect(find.text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.'), findsOneWidget);
    });
  });

  testWidgets('my suggestions show each status in words', (tester) async {
    Map<String, dynamic> item(int id, String status, {String? note}) => {
          'id': id, 'url': 'https://youtu.be/x$id', 'babId': 1, 'babName': 'باب الصبر', 'startSec': null,
          'endSec': null, 'reason': 'سبب $id', 'status': status, 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6, hours: 1)).toIso8601String(),
          'reviewNote': note, 'clipId': status == 'accepted' ? 3 : null,
        };
    final backend = FakeBackend()
      ..on('GET /api/v1/babs', [])
      ..on('GET /api/v1/me/submissions', {
        'items': [item(1, 'pending'), item(2, 'accepted'), item(3, 'rejected', note: 'موجود بالفعل')],
        'nextCursor': null,
      });
    await tester.pumpWidget(wrap(const HomeShell(), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اقتراحاتي').last);
    await tester.pumpAndSettle();

    expect(find.text('قيد المراجعة'), findsOneWidget);
    expect(find.text('تنتهي المهلة بعد 6 أيام'), findsOneWidget);
    expect(find.text('قُبل'), findsOneWidget);
    await reveal(tester, find.text('ملاحظة المشرف: موجود بالفعل'));
    expect(find.text('ملاحظة المشرف: موجود بالفعل'), findsOneWidget);
  });

  testWidgets('opening اقتراحاتي again reloads it, so a suggestion sent meanwhile shows', (tester) async {
    // Found on a device: the tab is kept alive, so a list loaded at sign-in missed the suggestion sent right after.
    final backend = FakeBackend()
      ..on('GET /api/v1/babs', [])
      ..on('GET /api/v1/me/submissions', {'items': [], 'nextCursor': null});
    await tester.pumpWidget(wrap(const HomeShell(), backend: backend, session: await signedInSession()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اقتراحاتي').last);
    await tester.pumpAndSettle();
    expect(find.text('قيد المراجعة'), findsNothing);

    backend.on('GET /api/v1/me/submissions', {
      'items': [
        {
          'id': 7, 'url': 'https://youtu.be/x', 'babId': 1, 'babName': 'باب الصبر', 'startSec': null,
          'endSec': null, 'reason': null, 'status': 'pending', 'createdAt': '2026-12-02T18:00:00Z',
          'expiresAt': DateTime.now().toUtc().add(const Duration(days: 6, hours: 1)).toIso8601String(),
          'reviewNote': null, 'clipId': null,
        }
      ],
      'nextCursor': null,
    });
    await tester.tap(find.text('الأبواب').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اقتراحاتي').last);
    await tester.pumpAndSettle();
    expect(find.text('قيد المراجعة'), findsOneWidget);
  });

  testWidgets('admin review: a row opens the suggestion, and it is accepted there as a new clip', (tester) async {
    final backend = FakeBackend();
    onReview(backend, [submissionJson(7, startSec: 2430)]);
    backend.on('POST /api/v1/admin/submissions/7/accept', {
      ...submissionJson(7, status: 'accepted'),
      'clipId': 11,
    });
    await tester.pumpWidget(wrap(const ReviewScreen(), backend: backend, session: await signedInSession(admin: true)));
    await tester.pumpAndSettle();
    expect(find.text('أعاد لي الأمل'), findsOneWidget);
    expect(find.text('سارة · من 40:30'), findsOneWidget);
    expect(find.text('قبول'), findsNothing, reason: 'no decision from the list');

    await openReview(tester, 'أعاد لي الأمل');
    await reveal(tester, find.widgetWithText(TextField, 'عنوان المقطع'));
    await tester.enterText(find.widgetWithText(TextField, 'عنوان المقطع'), 'الأمل بعد الشدة');
    await tester.pump();
    // The server could not compute this suggestion's length, so the admin must pick one.
    await reveal(tester, find.widgetWithText(FilledButton, 'قبول'));
    await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
    await tester.pumpAndSettle();
    // Still active (doc 41): it marks what is missing and sends nothing.
    expect(find.text('اختر نوع المقطع.'), findsOneWidget);
    expect(backend.requests.where((r) => r.url.path.endsWith('/accept')), isEmpty);
    ScaffoldMessenger.of(tester.element(find.text('عنوان المقطع'))).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await reveal(tester, find.text('مقطع متوسط'));
    await tester.tap(find.text('مقطع متوسط'));
    await tester.pump();
    await reveal(tester, find.widgetWithText(FilledButton, 'قبول'));
    await tester.tap(find.widgetWithText(FilledButton, 'قبول'));
    await tester.pumpAndSettle();

    final post = backend.requests.singleWhere((r) => r.method == 'POST' && r.url.path.endsWith('/accept'));
    final body = jsonDecode(post.body);
    expect(body['title'], 'الأمل بعد الشدة');
    expect(body['length'], 'medium');
    expect(body['version'], 1, reason: 'the version the decision was taken on');
    expect(body['babIds'], [1]);
    expect(find.text('قُبل الاقتراح'), findsOneWidget);
  });

  group('Google sign-in', () {
    testWidgets('sends the Google ID token to the backend and signs in', (tester) async {
      final backend = FakeBackend()
        ..on('POST /api/v1/auth/google', {
          'accessToken': 'ours',
          'expiresAt': DateTime.now().toUtc().add(const Duration(days: 14)).toIso8601String(),
          'user': {'id': 3, 'displayName': 'Adel Ahmed', 'email': 'adel@example.com', 'role': 'user'},
        });
      final google = FakeGoogle(token: 'from-google');
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: backend, google: google));
      await tester.tap(find.text('المتابعة بحساب Google'));
      await tester.pumpAndSettle();

      final post = backend.requests.singleWhere((r) => r.url.path == '/api/v1/auth/google');
      expect(jsonDecode(post.body), {'idToken': 'from-google'});
      expect(find.text('Adel Ahmed'), findsOneWidget); // the profile replaced the sign-in view

      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      // It asks first (doc 41); «إلغاء» keeps the person signed in.
      expect(find.text('تسجيل الخروج؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(google.signOuts, 0);
      expect(find.text('Adel Ahmed'), findsOneWidget);

      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AccountScreen.signOutConfirm));
      await tester.pumpAndSettle();
      expect(google.signOuts, 1);
      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
    });

    testWidgets('a cancelled picker changes nothing', (tester) async {
      final backend = FakeBackend();
      await tester.pumpWidget(
          wrap(const Scaffold(body: AccountScreen()), backend: backend, google: FakeGoogle(token: null)));
      await tester.tap(find.text('المتابعة بحساب Google'));
      await tester.pumpAndSettle();
      expect(backend.requests, isEmpty);
      expect(find.text('المتابعة بحساب Google'), findsOneWidget);
    });

    testWidgets('without client ids the button says it is not ready yet', (tester) async {
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()), backend: FakeBackend()));
      await tester.tap(find.text('المتابعة بحساب Google'));
      await tester.pump();
      expect(find.textContaining('سيعمل بعد ربط التطبيق'), findsOneWidget);
    });
  });
}
