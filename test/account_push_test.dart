import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/admin/review_item_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/notifications/push.dart';
import 'package:subul/notifications/reminders_screen.dart';

import 'broadcast_test.dart' show FakePush;
import 'helpers.dart';

/// NEXT-TASKS N19: personal notifications. The phone's token goes with the signed-in account (on by default, a switch
/// turns it off), it is removed before signing out, a message opens the accepted clip or the admin's review page.
void main() {
  group('the phone\'s token and the account', () {
    late List<String> calls;
    late bool signedIn;

    Broadcasts make(FakePush push, MemoryTokenStore store) => Broadcasts(
          push: push,
          notifier: FakeNotifier(),
          store: store,
          onTap: (_) {},
          register: (token, platform) async => calls.add('register $token $platform'),
          unregister: (token) async => calls.add('unregister $token'),
          signedIn: () => signedIn,
        );

    setUp(() {
      calls = [];
      signedIn = true;
    });

    test('signed in: registered at start (on by default); signed out: not', () async {
      await make(FakePush(), MemoryTokenStore()).start();
      expect(calls, ['register phone-token-1 android']);

      calls.clear();
      signedIn = false;
      final b = make(FakePush(), MemoryTokenStore());
      await b.start();
      expect(calls, isEmpty);
      signedIn = true;
      await b.syncAccount(); // what signing in does
      expect(calls, ['register phone-token-1 android']);
    });

    test('a renewed token is registered again', () async {
      final push = FakePush();
      await make(push, MemoryTokenStore()).start();
      push.phoneToken = 'phone-token-2';
      push.tokenChanged!('phone-token-2');
      await Future<void>.delayed(Duration.zero);
      expect(calls.last, 'register phone-token-2 android');
    });

    test('switched off: removed from the account, and kept off', () async {
      final store = MemoryTokenStore();
      final b = make(FakePush(), store);
      await b.start();
      await b.setAccountOn(false);
      expect(calls.last, 'unregister phone-token-1');
      expect(b.registered, isFalse);

      calls.clear();
      final again = make(FakePush(), store);
      await again.start();
      expect(again.accountOn, isFalse);
      expect(calls, isEmpty, reason: 'off is kept');
      await again.setAccountOn(true);
      expect(calls, ['register phone-token-1 android']);
    });

    test('before signing out the phone is removed; a phone without Firebase does nothing', () async {
      final b = make(FakePush(), MemoryTokenStore());
      await b.start();
      await b.beforeSignOut();
      expect(calls.last, 'unregister phone-token-1');

      calls.clear();
      final none = make(FakePush(fails: true), MemoryTokenStore());
      await none.start();
      await none.beforeSignOut();
      expect(calls, isEmpty);
    });

    test('an account message while the app is open shows on «تنبيهات حسابي»', () async {
      final push = FakePush();
      final phone = FakeNotifier();
      final b = Broadcasts(push: push, notifier: phone, store: MemoryTokenStore(), onTap: (_) {});
      await b.start();
      final target = pushTarget({'type': 'accepted', 'submissionId': '7', 'clipId': '5'});
      push.foreground!('قُبل اقتراحك', 'شكرًا', target.payload, target.channel);
      expect(phone.shown.single.channel, 'account');
      expect(phone.shown.single.payload, 'accepted:5');
    });
  });

  test('which message opens what', () {
    expect(pushTarget({'type': 'accepted', 'clipId': '5', 'submissionId': '7'}), (payload: 'accepted:5', channel: 'account'));
    expect(pushTarget({'type': 'review', 'submissionId': '7'}), (payload: 'review:7', channel: 'account'));
    expect(pushTarget({'type': 'broadcast', 'clipId': '3'}), (payload: 'broadcast:3', channel: 'broadcast'));
    expect(pushTarget({'type': 'accepted'}), (payload: 'broadcast', channel: 'broadcast'), reason: 'no clip: just the app');
    expect(AccountPayload.acceptedClip('accepted:5'), 5);
    expect(AccountPayload.reviewSubmission('review:7'), 7);
    expect(AccountPayload.acceptedClip('broadcast:5'), isNull);
  });

  group('on the screens', () {
    testWidgets('tapping «قُبل اقتراحك» opens the clip, «من اقتراحاتك»', (tester) async {
      final phone = FakeNotifier();
      final backend = FakeBackend()
        ..on('GET /api/v1/reminders', remindersJson())
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('GET /api/v1/clips/5', clipJson(5));
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone, session: await signedInSession()));
      await tester.pumpAndSettle();
      phone.tap('accepted:5');
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsOneWidget);
      expect(find.textContaining(acceptedClipCrumb), findsOneWidget);
    });

    testWidgets('an admin tapping «اقتراح جديد» lands on its review page', (tester) async {
      final phone = FakeNotifier();
      final backend = FakeBackend()
        ..on('GET /api/v1/reminders', remindersJson())
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('GET /api/v1/admin/submissions/count', {'pending': 1});
      onReview(backend, [submissionJson(7)]);
      await tester.pumpWidget(
          wrap(const HomeShell(), backend: backend, notifier: phone, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      phone.tap('review:7');
      await tester.pumpAndSettle();
      expect(find.byType(ReviewItemScreen), findsOneWidget);

    });

    testWidgets('a user tapping «اقتراح جديد» (a stale message) stays where they are', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/reminders', remindersJson())
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      onReview(backend, [submissionJson(7)]);
      final userPhone = FakeNotifier();
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: userPhone, session: await signedInSession()));
      await tester.pumpAndSettle();
      userPhone.tap('review:7');
      await tester.pumpAndSettle();
      expect(find.byType(ReviewItemScreen), findsNothing);
    });

    testWidgets('signing out removes this phone from the account first, while still signed in', (tester) async {
      final backend = FakeBackend()
        ..on('PUT /api/v1/me/push-device', null, status: 204)
        ..on('POST /api/v1/me/push-device/delete', null, status: 204);
      final session = await signedInSession();
      final api = SubulApi(ApiClient(
          baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client, token: () => session.token));
      final b = Broadcasts(
        push: FakePush(),
        notifier: FakeNotifier(),
        store: MemoryTokenStore(),
        onTap: (_) {},
        register: api.registerPushDevice,
        unregister: api.unregisterPushDevice,
        signedIn: () => session.isSignedIn,
      );
      await b.start();
      expect(b.registered, isTrue);
      await tester.pumpWidget(
          wrap(const Scaffold(body: AccountScreen()), backend: backend, session: session, broadcasts: b));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('تسجيل الخروج'));
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AccountScreen.signOutConfirm));
      await tester.pumpAndSettle();

      final removed = backend.requests.singleWhere((r) => r.url.path == '/api/v1/me/push-device/delete');
      expect(removed.headers['Authorization'], 'Bearer token', reason: 'sent before the session was cleared');
      expect(jsonDecode(removed.body), {'token': 'phone-token-1'});
      expect(session.isSignedIn, isFalse);
    });

    testWidgets('the switch shows for a signed-in user only', (tester) async {
      final b = Broadcasts(push: FakePush(), notifier: FakeNotifier(), store: MemoryTokenStore(), onTap: (_) {});
      await b.start();
      final backend = FakeBackend()..on('GET /api/v1/reminders', remindersJson());
      await tester.pumpWidget(wrap(const RemindersScreen(),
          backend: backend, notifier: FakeNotifier(), broadcasts: b, session: await signedInSession()));
      await tester.pumpAndSettle();
      await reveal(tester, find.text(AccountPushSwitch.title));
      expect(find.text('حين يُقبل اقتراح أرسلته.'), findsOneWidget);

      await tester.pumpWidget(wrap(const RemindersScreen(), backend: backend, notifier: FakeNotifier(), broadcasts: b));
      await tester.pumpAndSettle();
      expect(find.text(AccountPushSwitch.title), findsNothing);
    });
  });
}
