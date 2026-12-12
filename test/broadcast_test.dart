import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/abwab/abwab_screen.dart';
import 'package:subul/features/abwab/announcement_card.dart';
import 'package:subul/features/admin/broadcast_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/notifications/push.dart';
import 'package:subul/notifications/reminders_screen.dart';

import 'helpers.dart';

/// NEXT-TASKS N18: the admin's broadcast to every user. On the phone: the topic, the user's switch, a broadcast while
/// the app is open, a tap that opens the clip; the home screen's card; the admin's send screen.
class FakePush implements PushChannel {
  FakePush({this.fails = false});

  bool fails;
  final List<String> calls = [];
  void Function(String payload)? tap;
  void Function(String title, String body, String payload, String channel)? foreground;
  void Function(String token)? tokenChanged;
  String? phoneToken = 'phone-token-1';

  @override
  bool get supported => true;

  @override
  Future<void> init({
    required void Function(String payload) onTap,
    required void Function(String title, String body, String payload, String channel) onForeground,
    void Function(String token)? onToken,
  }) async {
    if (fails) throw Exception('no Google services');
    tap = onTap;
    foreground = onForeground;
    tokenChanged = onToken;
    calls.add('init');
  }

  @override
  Future<void> subscribe(String topic) async => calls.add('subscribe $topic');

  @override
  Future<void> unsubscribe(String topic) async => calls.add('unsubscribe $topic');

  @override
  Future<String?> token() async => phoneToken;
}

void main() {
  group('on the phone', () {
    test('joins the topic (all-dev in debug and test builds), and leaves it when switched off, kept', () async {
      final push = FakePush();
      final store = MemoryTokenStore();
      final b = Broadcasts(push: push, notifier: FakeNotifier(), store: store, onTap: (_) {});
      await b.start();
      expect(push.calls, ['init', 'subscribe all-dev']);
      expect(b.on, isTrue);
      expect(b.ready, isTrue);

      await b.setOn(false);
      expect(push.calls.last, 'unsubscribe all-dev');
      final again = Broadcasts(push: push, notifier: FakeNotifier(), store: store, onTap: (_) {});
      await again.start();
      expect(again.on, isFalse);
      expect(push.calls.last, 'unsubscribe all-dev', reason: 'the choice is kept');
    });

    test('a broadcast while the app is open is shown on the «تنبيهات مهمة» channel; a tap goes to onTap', () async {
      final push = FakePush();
      final phone = FakeNotifier();
      String? tapped;
      final b = Broadcasts(push: push, notifier: phone, store: MemoryTokenStore(), onTap: (p) => tapped = p);
      await b.start();
      push.foreground!('مقطع مهم', 'شاهده الآن', BroadcastPayload.of(5), 'broadcast');
      expect(phone.shown.single.channel, 'broadcast');
      expect(phone.shown.single.title, 'مقطع مهم');
      expect(phone.shown.single.payload, 'broadcast:5');
      push.tap!('broadcast:5');
      expect(tapped, 'broadcast:5');
    });

    test('a phone where Firebase can\'t start: no error, just not ready', () async {
      final b = Broadcasts(push: FakePush(fails: true), notifier: FakeNotifier(), store: MemoryTokenStore(),
          onTap: (_) {});
      await b.start();
      expect(b.ready, isFalse);
    });

    test('the payload carries the clip', () {
      expect(BroadcastPayload.of(null), 'broadcast');
      expect(BroadcastPayload.fromData({'type': 'broadcast', 'clipId': '12'}), 'broadcast:12');
      expect(BroadcastPayload.fromData({'type': 'broadcast'}), 'broadcast');
      expect(BroadcastPayload.isBroadcast('broadcast:12'), isTrue);
      expect(BroadcastPayload.isBroadcast('daily'), isFalse);
      expect(BroadcastPayload.clipIdOf('broadcast:12'), 12);
      expect(BroadcastPayload.clipIdOf('broadcast'), isNull);
    });

    testWidgets('tapping a broadcast opens its clip, on its own', (tester) async {
      final phone = FakeNotifier();
      final backend = FakeBackend()
        ..on('GET /api/v1/reminders', remindersJson())
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('GET /api/v1/clips/5', clipJson(5));
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();
      phone.tap('broadcast:5');
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsOneWidget);
      expect(find.textContaining(broadcastClipCrumb), findsOneWidget);
    });

    testWidgets('the switch in التذكيرات turns them off', (tester) async {
      final push = FakePush();
      final b = Broadcasts(push: push, notifier: FakeNotifier(), store: MemoryTokenStore(), onTap: (_) {});
      await b.start();
      final backend = FakeBackend()..on('GET /api/v1/reminders', remindersJson());
      await tester.pumpWidget(
          wrap(const RemindersScreen(), backend: backend, notifier: FakeNotifier(), broadcasts: b));
      await tester.pumpAndSettle();
      await reveal(tester, find.text(BroadcastsSwitch.title));
      await tester.tap(find.text(BroadcastsSwitch.title));
      await tester.pumpAndSettle();
      expect(b.on, isFalse);
      expect(push.calls.last, 'unsubscribe all-dev');
    });
  });

  group('the home screen', () {
    FakeBackend home(Object? announcement, {int status = 200}) => FakeBackend()
      ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
      ..on('GET /api/v1/announcement', announcement, status: status)
      ..on('GET /api/v1/clips/5', clipJson(5));

    Map<String, dynamic> announcement({int id = 3, int? clipId = 5}) => {
          'id': id, 'title': 'مقطع مهم', 'body': 'شاهده الليلة', 'clipId': clipId,
          'sentAt': '2026-12-10T10:00:00Z',
        };

    testWidgets('shows the newest broadcast above the abwab; «شاهد المقطع» opens it; «إخفاء» hides it',
        (tester) async {
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(announcement())));
      await tester.pumpAndSettle();
      expect(find.text('مقطع مهم'), findsOneWidget);
      expect(find.text('شاهده الليلة'), findsOneWidget);

      await tester.tap(find.text(AnnouncementCard.watchLabel));
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(ClipScreen))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text(AnnouncementCard.hideLabel));
      await tester.pumpAndSettle();
      expect(find.text('مقطع مهم'), findsNothing);
      expect(find.text('باب التوبة'), findsOneWidget);
    });

    testWidgets('none in the last week (204), or an older server: nothing, the abwab as before', (tester) async {
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(null, status: 204)));
      await tester.pumpAndSettle();
      expect(find.byType(Card).evaluate().where((e) => find.text(AnnouncementCard.hideLabel).evaluate().isNotEmpty),
          isEmpty);
      await tester.pumpWidget(wrap(const AbwabScreen(),
          backend: home({'status': 404, 'detail': 'x'}, status: 404)));
      await tester.pumpAndSettle();
      expect(find.text(AnnouncementCard.hideLabel), findsNothing);
      expect(find.text('باب التوبة'), findsOneWidget);
    });

    testWidgets('without a clip: no «شاهد المقطع»', (tester) async {
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(announcement(clipId: null))));
      await tester.pumpAndSettle();
      expect(find.text('مقطع مهم'), findsOneWidget);
      expect(find.text(AnnouncementCard.watchLabel), findsNothing);
    });
  });

  group('the admin\'s send screen', () {
    Map<String, dynamic> sent({bool pushed = true, String? error}) => {
          'id': 3, 'title': 'مقطع مهم', 'body': 'شاهده', 'clipId': null, 'clipTitle': null,
          'sentAt': '2026-12-10T10:00:00Z', 'pushed': pushed, 'pushError': error,
        };

    Future<FakeBackend> open(WidgetTester tester, {Object? answer, int status = 201}) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/admin/broadcasts', [])
        ..on('POST /api/v1/admin/broadcasts', answer ?? sent(), status: status);
      await tester.pumpWidget(
          wrap(const BroadcastScreen(), backend: backend, session: await signedInSession(admin: true)));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> fillAndSend(WidgetTester tester, {bool confirm = true}) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'العنوان'), ' مقطع مهم ');
      await tester.enterText(find.widgetWithText(TextFormField, 'الرسالة'), 'شاهده');
      await tester.pumpAndSettle();
      await reveal(tester, find.text(BroadcastScreen.sendLabel));
      await tester.tap(find.text(BroadcastScreen.sendLabel));
      await tester.pumpAndSettle();
      expect(find.text(BroadcastScreen.confirmTitle), findsOneWidget);
      await tester.tap(find.text(confirm ? 'أرسل' : 'إلغاء'));
      await tester.pumpAndSettle();
    }

    testWidgets('the preview follows the text; it asks first, then sends and says it reached the phones',
        (tester) async {
      final backend = await open(tester);
      await fillAndSend(tester);
      final post = backend.requests.singleWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body), {'title': 'مقطع مهم', 'body': 'شاهده', 'clipId': null});
      expect(find.text(BroadcastScreen.sent), findsOneWidget);
    });

    testWidgets('cancelling the question sends nothing; empty fields are marked and nothing is sent', (tester) async {
      final backend = await open(tester);
      await fillAndSend(tester, confirm: false);
      expect(backend.requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.enterText(find.widgetWithText(TextFormField, 'العنوان'), '');
      await tester.pumpAndSettle();
      await reveal(tester, find.text(BroadcastScreen.sendLabel));
      await tester.tap(find.text(BroadcastScreen.sendLabel));
      await tester.pumpAndSettle();
      expect(find.text('اكتب عنوانًا.'), findsOneWidget);
      expect(find.text(BroadcastScreen.confirmTitle), findsNothing);
    });

    testWidgets('push not set up: says it was saved and shown in the app, but did not reach the phones',
        (tester) async {
      await open(tester, answer: sent(pushed: false, error: 'Push is not set up on this server (app.push)'));
      await fillAndSend(tester);
      expect(find.textContaining(BroadcastScreen.notPushed), findsOneWidget);
    });

    testWidgets('the daily limit is explained in Arabic', (tester) async {
      await open(tester, answer: {'status': 429, 'detail': 'At most 5'}, status: 429);
      await fillAndSend(tester);
      expect(find.textContaining('أُرسلت تنبيهات كثيرة اليوم'), findsOneWidget);
    });
  });
}
