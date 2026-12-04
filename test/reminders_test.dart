import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/app_scope.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/common/format.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/abwab/abwab_screen.dart';
import 'package:subul/features/account/account_screen.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/features/suggest/suggest_screen.dart';
import 'package:subul/notifications/reminder_config.dart';
import 'package:subul/notifications/reminders.dart';
import 'package:subul/notifications/reminders_screen.dart';

import 'helpers.dart';

/// The daily and the suggest reminders: what the server says, what the user chooses, what gets
/// scheduled on the phone, and what a tap opens.
void main() {
  group('server settings', () {
    test('are read leniently: bad days dropped, sorted, a reminder without text is off', () {
      final c = ReminderConfig.fromJson({
        'daily': {'enabled': true, 'title': ' t ', 'body': 'b', 'time': '07:05', 'days': [7, 1, 9, 1, 'x'], 'babSlug': ' tazkiya '},
        'suggest': {'enabled': true, 'title': '', 'body': 'b', 'time': '21:00', 'days': [2]},
      });
      expect(c.daily.enabled, isTrue);
      expect(c.daily.title, 't');
      expect((c.daily.hour, c.daily.minute), (7, 5));
      expect(c.daily.days, [1, 7]);
      expect(c.daily.babSlug, 'tazkiya');
      expect(c.suggest.enabled, isFalse);
      expect(ReminderConfig.fromJson({}).anyEnabled, isFalse);
    });

    test('times', () {
      expect(parseTime('20:00'), (20, 0));
      expect(parseTime('7:30'), (7, 30));
      expect(parseTime('24:00'), isNull);
      expect(parseTime('8pm'), isNull);
      expect(formatTime(7, 5), '07:05');
      expect(timeOfDayLabel(20, 0), '8:00 م');
      expect(timeOfDayLabel(0, 15), '12:15 ص');
      expect(timeOfDayLabel(12, 0), '12:00 م');
    });

    test('days read from Saturday', () {
      expect(weekdaysLabel([1, 2, 3, 4, 5, 6, 7]), 'كل يوم');
      expect(weekdaysLabel([2, 5]), 'الثلاثاء والجمعة');
      expect(weekdaysLabel([1, 6, 4]), 'السبت والاثنين والخميس');
      expect(weekdaysLabel([5]), 'الجمعة');
    });
  });

  group('scheduling', () {
    late FakeBackend backend;
    late FakeNotifier phone;
    late MemoryTokenStore store;

    Reminders make() => Reminders(
          api: SubulApi(ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client)),
          notifier: phone,
          store: store,
        );

    setUp(() {
      backend = FakeBackend()..on('GET /api/v1/reminders', remindersJson());
      phone = FakeNotifier();
      store = MemoryTokenStore();
    });

    test('nothing is scheduled, and no permission asked, until the user answers', () async {
      final r = make();
      await r.start();
      expect(r.shouldAsk, isTrue);
      expect(phone.scheduled, isEmpty);
      expect(phone.permissionRequests, 0);
    });

    test('yes: asks once, then every day at 20:00 and Tuesday/Friday at 21:00', () async {
      final r = make();
      await r.start();
      await r.answer(true);
      expect(phone.permissionRequests, 1);
      expect(r.shouldAsk, isFalse);
      final daily = phone.of(ReminderPayload.daily).toList();
      expect(daily.map((d) => d.weekday), unorderedEquals([1, 2, 3, 4, 5, 6, 7]));
      expect(daily.every((d) => d.hour == 20 && d.minute == 0 && d.body.contains('تزكية النفس')), isTrue);
      final suggest = phone.of(ReminderPayload.suggest).toList();
      expect(suggest.map((d) => d.weekday), unorderedEquals([2, 5]));
      expect(suggest.every((d) => d.hour == 21), isTrue);
      expect(phone.scheduled.keys, containsAll([1001, 1007, 2002, 2005]));
    });

    test('no: nothing scheduled and the card does not come back', () async {
      final r = make();
      await r.start();
      await r.answer(false);
      expect(phone.scheduled, isEmpty);
      expect(phone.permissionRequests, 0);

      final again = make();
      await again.start();
      expect(again.shouldAsk, isFalse);
      expect(again.dailyOn, isFalse);
    });

    test('switching one off and moving the other keeps only what the user wants', () async {
      final r = make();
      await r.start();
      await r.answer(true);
      await r.setSuggestOn(false);
      await r.setDailyTime(7, 30);
      expect(phone.of(ReminderPayload.suggest), isEmpty);
      expect(phone.of(ReminderPayload.daily).every((d) => d.hour == 7 && d.minute == 30), isTrue);

      // Remembered after a restart.
      phone.scheduled.clear();
      final again = make();
      await again.start();
      expect(again.dailyTime, (7, 30));
      expect(again.suggestOn, isFalse);
      expect(phone.of(ReminderPayload.daily), hasLength(7));
    });

    test('the server can change the wording and the days without an app update', () async {
      final r = make();
      await r.start();
      await r.answer(true);
      backend.on('GET /api/v1/reminders', remindersJson(dailyDays: [5], suggest: false));
      await r.refresh();
      expect(phone.of(ReminderPayload.daily).map((d) => d.weekday), [5]);
      expect(phone.of(ReminderPayload.suggest), isEmpty);
    });

    test('offline at start: the last settings from the server are used', () async {
      backend.on('GET /api/v1/reminders', remindersJson(dailyTime: '06:15'));
      final first = make();
      await first.start();
      await first.answer(true);

      backend.fail('GET /api/v1/reminders', 503);
      phone.scheduled.clear();
      final offline = make();
      await offline.start();
      expect(phone.of(ReminderPayload.daily).first.hour, 6);
    });

    test('permission refused: remembered, so the screen can explain', () async {
      phone.allow = false;
      final r = make();
      await r.start();
      await r.answer(true);
      expect(r.permission, isFalse);
    });

    test('daily clips go in order, one per tap, and start over', () async {
      final r = make();
      await r.start();
      expect([for (var i = 0; i < 4; i++) r.nextDailyIndex(3)], [0, 1, 2, 0]);
      expect(make().nextDailyIndex(3), 0); // not loaded yet: starts at 0
      final again = make();
      await again.start();
      expect(again.nextDailyIndex(3), 1); // remembered across restarts
    });
  });

  group('screens', () {
    FakeBackend home() => FakeBackend()
      ..on('GET /api/v1/reminders', remindersJson())
      ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);

    testWidgets('the home card asks once; yes turns the reminders on', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsOneWidget);
      expect(find.textContaining('الثلاثاء والجمعة'), findsOneWidget);

      await tester.tap(find.text('نعم، ذكّرني'));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsNothing);
      expect(phone.permissionRequests, 1);
      expect(phone.scheduled, hasLength(9));
    });

    testWidgets('"ليس الآن" hides the card and schedules nothing', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ليس الآن'));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsNothing);
      expect(phone.scheduled, isEmpty);
    });

    testWidgets('no card and no bell where reminders do not exist', (tester) async {
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home()));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsNothing);
      expect(find.byTooltip('التذكيرات'), findsNothing);
    });

    testWidgets('the bell opens the reminders screen, where each one can be switched', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('التذكيرات'));
      await tester.pumpAndSettle();

      expect(find.byType(RemindersScreen), findsOneWidget);
      expect(find.text('مقطع اليوم'), findsOneWidget);
      expect(find.text('اقتراح مقطع'), findsOneWidget);
      expect(find.text('كل يوم · 8:00 م'), findsNothing); // off until the user turns it on

      await tester.tap(find.widgetWithText(SwitchListTile, 'مقطع اليوم'));
      await tester.pumpAndSettle();
      expect(find.text('كل يوم · 8:00 م'), findsOneWidget);
      expect(phone.of(ReminderPayload.daily), hasLength(7));
      expect(phone.of(ReminderPayload.suggest), isEmpty);
    });

    testWidgets('a blocked phone is explained on the reminders screen', (tester) async {
      final phone = FakeNotifier(allow: false);
      await tester.pumpWidget(wrap(const RemindersScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'مقطع اليوم'));
      await tester.pumpAndSettle();
      expect(find.textContaining('الإشعارات مقفلة لسُبُل'), findsOneWidget);
    });

    testWidgets('tapping the daily reminder opens the next clip of تزكية النفس', (tester) async {
      final phone = FakeNotifier();
      final backend = home()
        ..on('GET /api/v1/babs/tazkiya/clips', {
          'bab': babJson(9, 'tazkiya', 'تزكية النفس', clips: 2),
          'items': [clipJson(1), clipJson(2)],
          'nextCursor': null,
        });
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.daily);
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsOneWidget);
      expect(find.text('مقطع 1'), findsWidgets);

      Navigator.of(tester.element(find.byType(ClipScreen))).pop();
      await tester.pumpAndSettle();
      phone.tap(ReminderPayload.daily);
      await tester.pumpAndSettle();
      expect(find.text('مقطع 2'), findsWidgets); // the next one, not the same again
    });

    testWidgets('a reminder that started the app is opened once the home screen is up', (tester) async {
      final phone = FakeNotifier(launch: ReminderPayload.suggest);
      await tester.pumpWidget(wrap(const HomeShell(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestScreen), findsOneWidget);
    });

    testWidgets('daily bab missing on the server: a short message, the app stays on home', (tester) async {
      final phone = FakeNotifier();
      final backend = home()..fail('GET /api/v1/babs/tazkiya/clips', 404, detail: 'Bab tazkiya not found');
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();
      phone.tap(ReminderPayload.daily);
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsNothing);
      expect(find.text('باب مقطع اليوم غير متاح الآن.'), findsOneWidget);
    });
  });

  group('admin badge', () {
    testWidgets('shows how many suggestions wait, on the tab and on the review entry', (tester) async {
      final backend = FakeBackend()
        ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')])
        ..on('GET /api/v1/admin/submissions/count', {'pending': 3});
      await tester.pumpWidget(
          wrap(const HomeShell(), backend: backend, session: await signedInSession(admin: true), badges: true));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget); // the tab badge

      await tester.tap(find.text('حسابي'));
      await tester.pumpAndSettle();
      expect(find.text('3 اقتراحات تنتظر المراجعة'), findsOneWidget);
    });

    testWidgets('users never ask for the count', (tester) async {
      final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, session: await signedInSession(), badges: true));
      await tester.pumpAndSettle();
      expect(backend.count('GET /api/v1/admin/submissions/count'), 0);
    });

    testWidgets('the account screen lists the reminders for signed-in users', (tester) async {
      final backend = FakeBackend()..on('GET /api/v1/reminders', remindersJson());
      await tester.pumpWidget(wrap(const Scaffold(body: AccountScreen()),
          backend: backend, session: await signedInSession(), notifier: FakeNotifier()));
      await tester.pumpAndSettle();
      expect(find.text('التذكيرات'), findsOneWidget);
      expect(AppScope.of(tester.element(find.byType(AccountScreen))).reminders, isNotNull);
    });
  });
}
