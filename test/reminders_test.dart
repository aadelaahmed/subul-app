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
import 'package:subul/models/models.dart';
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

    test('the daily plan in words, and a day in both lists counts as long', () {
      expect(dailyPlanText(ReminderConfig.fromJson(remindersJson())),
          'مقطع متوسط يوم الثلاثاء، ومقطع طويل يوم الجمعة، ومقطع قصير في باقي الأيام.');
      expect(dailyPlanText(ReminderConfig.fromJson(remindersJson(byLength: false))),
          'مقطع اليوم من باب تزكية النفس في انتظارك');
      expect(dailyPlanText(ReminderConfig.fromJson(remindersJson(mediumDays: [4, 2], longDays: []))),
          'مقطع متوسط أيام الثلاثاء والخميس، ومقطع قصير في باقي الأيام.');
      final clash = DailyLengths.fromJson({'enabled': true, 'mediumDays': [5], 'longDays': [5]});
      expect(clash.mediumDays, isEmpty);
      expect(clash.kindOn(5), ClipLength.long);
      expect(DailyLengths.fromJson(null).kindOn(5), isNull); // an older server: any clip
    });

    test('a daily payload names its kind', () {
      expect(ReminderPayload.dailyOf(ClipLength.medium), 'daily.medium');
      expect(ReminderPayload.dailyOf(null), 'daily');
      expect(ReminderPayload.kindOf('daily.long'), ClipLength.long);
      expect(ReminderPayload.kindOf('daily'), isNull);
      expect(ReminderPayload.isDaily('daily.short'), isTrue);
      expect(ReminderPayload.isDaily(ReminderPayload.suggest), isFalse);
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

    Reminders make({DateTime Function()? clock}) => Reminders(
          api: SubulApi(ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client)),
          notifier: phone,
          store: store,
          clock: clock,
        );

    /// A bab of [ids] served [perPage] at a time; the cursor is the position of the next clip.
    Future<BabClips> Function(String?) pages(List<int> ids, {int perPage = 2}) => (cursor) async {
          final from = int.parse(cursor ?? '0');
          final to = (from + perPage).clamp(0, ids.length);
          return BabClips(
            bab: Bab.fromJson(babJson(9, 'tazkiya', 'تزكية النفس', clips: ids.length)),
            items: [for (final id in ids.sublist(from, to)) Clip.fromJson(clipJson(id))],
            nextCursor: to < ids.length ? '$to' : null,
          );
        };

    Future<int?> next(Reminders r, List<int> ids, {int perPage = 2}) async {
      final pick = await r.nextDailyClip(pages(ids, perPage: perPage));
      return pick?.clips[pick.index].id;
    }

    setUp(() {
      backend = FakeBackend()..on('GET /api/v1/reminders', remindersJson());
      phone = FakeNotifier();
      store = MemoryTokenStore();
    });

    test('first start: reminders are on, the phone is asked once, no card', () async {
      final r = make();
      await r.start();
      expect(phone.permissionRequests, 1);
      expect(r.shouldAsk, isFalse);
      expect(phone.of(ReminderPayload.daily), hasLength(7));
      expect(phone.of(ReminderPayload.suggest), hasLength(2));

      final again = make();
      await again.start();
      expect(phone.permissionRequests, 1); // once, not on every start
    });

    test('the week: short most days, medium on Tuesday, long on Friday, each with its own text', () async {
      final r = make();
      await r.start();
      final daily = {for (final d in phone.of(ReminderPayload.daily)) d.weekday: d};
      expect(daily.keys, unorderedEquals([1, 2, 3, 4, 5, 6, 7]));
      expect(daily.values.every((d) => d.hour == 20 && d.minute == 0 && d.body.contains('تزكية النفس')), isTrue);
      expect(daily[2]!.payload, 'daily.medium');
      expect(daily[2]!.body, contains('متوسط'));
      expect(daily[5]!.payload, 'daily.long');
      expect(daily[5]!.body, contains('الجمعة'));
      for (final d in [6, 7, 1, 3, 4]) {
        expect(daily[d]!.payload, 'daily.short');
        expect(daily[d]!.body, contains('قصير'));
      }
      final suggest = phone.of(ReminderPayload.suggest).toList();
      expect(suggest.map((d) => d.weekday), unorderedEquals([2, 5]));
      expect(suggest.every((d) => d.hour == 21), isTrue);
      expect(phone.scheduled.keys, containsAll([1001, 1007, 2002, 2005]));
    });

    test('the server moves the days without an app update, or turns the plan off', () async {
      backend.on('GET /api/v1/reminders', remindersJson(mediumDays: [3], longDays: [4]));
      final r = make();
      await r.start();
      final daily = {for (final d in phone.of(ReminderPayload.daily)) d.weekday: d.payload};
      expect([daily[2], daily[3], daily[4], daily[5]], ['daily.short', 'daily.medium', 'daily.long', 'daily.short']);

      backend.on('GET /api/v1/reminders', remindersJson(byLength: false));
      await r.refresh();
      expect(phone.of(ReminderPayload.daily).every((d) => d.payload == 'daily'), isTrue);
      expect(phone.of(ReminderPayload.daily).first.body, 'مقطع اليوم من باب تزكية النفس في انتظارك');
    });

    test('refused at first start: the card offers it; "not now" switches both off for good', () async {
      phone.allow = false;
      final r = make();
      await r.start();
      expect(r.permission, isFalse);
      expect(r.shouldAsk, isTrue);
      await r.answer(false);
      expect(phone.scheduled, isEmpty);
      expect(r.shouldAsk, isFalse);

      final again = make();
      await again.start();
      expect(again.shouldAsk, isFalse);
      expect(again.dailyOn, isFalse);
      expect(phone.permissionRequests, 1);
    });

    test('refused, then yes on the card: the phone is asked again; allowed now, the card goes', () async {
      phone.allow = false;
      final r = make();
      await r.start();
      phone.allow = true;
      await r.answer(true);
      expect(phone.permissionRequests, 2);
      expect(r.shouldAsk, isFalse);
      expect(phone.of(ReminderPayload.daily), hasLength(7));
    });

    test('refused twice: the card says where to allow it, and "OK" hides it for good', () async {
      phone.allow = false;
      final r = make();
      await r.start();
      await r.answer(true);
      expect(r.askedAgain, isTrue);
      expect(r.shouldAsk, isTrue);
      expect(r.dailyOn, isTrue); // still on: allowing notifications in the phone settings is enough
      await r.dismissCard();
      expect(r.shouldAsk, isFalse);

      final again = make();
      await again.start();
      expect(again.shouldAsk, isFalse);
    });

    test('someone who said no to the old opt-in card keeps their choice and is not asked', () async {
      await store.write('reminders.answered', 'true');
      await store.write('reminders.daily.on', 'false');
      await store.write('reminders.suggest.on', 'false');
      final r = make();
      await r.start();
      expect(phone.permissionRequests, 0);
      expect(phone.scheduled, isEmpty);
      expect(r.shouldAsk, isFalse);
    });

    test('switching one off and moving the other keeps only what the user wants', () async {
      final r = make();
      await r.start();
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
      backend.on('GET /api/v1/reminders', remindersJson(dailyDays: [5], suggest: false));
      await r.refresh();
      expect(phone.of(ReminderPayload.daily).map((d) => d.weekday), [5]);
      expect(phone.of(ReminderPayload.suggest), isEmpty);
    });

    test('offline at start: the last settings from the server are used', () async {
      backend.on('GET /api/v1/reminders', remindersJson(dailyTime: '06:15'));
      final first = make();
      await first.start();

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
      expect(r.permission, isFalse);
    });

    test('daily clips go in order across pages, start over after the last, and are remembered', () async {
      final r = make();
      await r.start();
      const ids = [11, 12, 13, 14, 15];
      expect([for (var i = 0; i < 6; i++) await next(r, ids)], [11, 12, 13, 14, 15, 11]);

      final again = make();
      await again.start();
      expect(await next(again, ids), 12); // remembered across restarts
    });

    test('each kind of clip goes round on its own', () async {
      final r = make();
      await r.start();
      Future<int?> nextOf(ClipLength kind, List<int> ids) async {
        final pick = await r.nextDailyClip(pages(ids), kind: kind);
        return pick?.clips[pick.index].id;
      }

      expect(await nextOf(ClipLength.short, [1, 2, 3]), 1);
      expect(await nextOf(ClipLength.long, [9]), 9);
      expect(await nextOf(ClipLength.short, [1, 2, 3]), 2); // the long one did not move the short ones on
      expect(await nextOf(ClipLength.medium, [5, 6]), 5);
      expect(await nextOf(ClipLength.short, [1, 2, 3]), 3);
      expect(await nextOf(ClipLength.medium, [5, 6]), 6);
    });

    test('a long bab: clips past the first page get their turn too', () async {
      final r = make();
      await r.start();
      final ids = [for (var i = 1; i <= 250; i++) i];
      for (var i = 1; i <= 100; i++) {
        await next(r, ids, perPage: 100);
      }
      final pick = await r.nextDailyClip(pages(ids, perPage: 100));
      expect(pick!.clips[pick.index].id, 101);
      expect(pick.clips, hasLength(200)); // read two pages, not the whole bab
      expect(pick.nextCursor, '200'); // "next" can go on from there
    });

    test('the last clip was hidden: the one now in its place comes next', () async {
      final r = make();
      await r.start();
      expect([await next(r, [1, 2, 3, 4, 5]), await next(r, [1, 2, 3, 4, 5])], [1, 2]);
      expect(await next(r, [1, 3, 4, 5]), 3); // 2 is gone: 3 moved into its place
      expect(await next(r, [1, 3, 4, 5]), 4);
    });

    test('an older app version saved only a position: it goes on from there', () async {
      await store.write('reminders.daily.index', '2');
      final r = make();
      await r.start();
      expect(await next(r, [7, 8, 9, 10]), 9);
      expect(await next(r, [7, 8, 9, 10]), 10);
    });

    test('an empty bab opens nothing', () async {
      final r = make();
      await r.start();
      expect(await r.nextDailyClip(pages([])), isNull);
    });

    test('notifications switched off in the phone settings are noticed, and switched on again', () async {
      final r = make();
      await r.start();
      expect(r.permission, isTrue);
      expect(r.blocked, isFalse);

      phone.enabled = false;
      await r.resumed();
      expect(r.permission, isFalse);
      expect(r.blocked, isTrue);

      phone.enabled = true;
      await r.resumed();
      expect(r.blocked, isFalse);
      expect(phone.permissionRequests, 1); // checked, never asked again
    });

    test('with both reminders off, a blocked phone needs no banner', () async {
      final r = make();
      await r.start();
      await r.answer(false);
      phone.enabled = false;
      await r.checkPermission();
      expect(r.permission, isFalse);
      expect(r.blocked, isFalse);
    });

    test('the server settings are read again on resume, at most once a day', () async {
      var now = DateTime(2026, 12, 5, 9);
      final r = make(clock: () => now);
      await r.start();
      expect(backend.count('GET /api/v1/reminders'), 1);

      now = now.add(const Duration(hours: 5));
      await r.resumed();
      expect(backend.count('GET /api/v1/reminders'), 1);

      backend.on('GET /api/v1/reminders', remindersJson(dailyTime: '06:30'));
      now = now.add(const Duration(hours: 20));
      await r.resumed();
      expect(backend.count('GET /api/v1/reminders'), 2);
      expect(phone.of(ReminderPayload.daily).first.hour, 6); // rescheduled with the new time

      final restarted = make(clock: () => now.add(const Duration(hours: 1)));
      await restarted.start(); // a start always asks
      await restarted.resumed(); // a resume right after it does not
      expect(backend.count('GET /api/v1/reminders'), 3);
    });

    test('offline at start: tried again on the next resume', () async {
      backend.fail('GET /api/v1/reminders', 503);
      final r = make();
      await r.start();
      backend.on('GET /api/v1/reminders', remindersJson());
      await r.resumed();
      expect(backend.count('GET /api/v1/reminders'), 2);
      await r.resumed();
      expect(backend.count('GET /api/v1/reminders'), 2);
    });
  });

  group('screens', () {
    FakeBackend home() => FakeBackend()
      ..on('GET /api/v1/reminders', remindersJson())
      ..on('GET /api/v1/babs', [babJson(1, 'tawba', 'باب التوبة')]);

    testWidgets('first open asks the phone; allowed, home shows no card', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      expect(phone.permissionRequests, 1);
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsNothing);
      expect(phone.scheduled, hasLength(9));
    });

    testWidgets('refused on first open: the home card asks again; yes turns them on', (tester) async {
      final phone = FakeNotifier(allow: false);
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsOneWidget);
      expect(find.textContaining('مقطع متوسط يوم الثلاثاء'), findsOneWidget);
      expect(find.textContaining('الثلاثاء والجمعة'), findsOneWidget);

      phone.allow = true;
      await tester.tap(find.text('نعم، ذكّرني'));
      await tester.pumpAndSettle();
      expect(find.text('نذكّرك بمقطع كل يوم؟'), findsNothing);
      expect(phone.permissionRequests, 2);
    });

    testWidgets('refused twice: the card says where to allow it; "حسنًا" hides it', (tester) async {
      final phone = FakeNotifier(allow: false);
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نعم، ذكّرني'));
      await tester.pumpAndSettle();
      expect(find.text('الإشعارات مقفلة لسُبُل'), findsOneWidget);
      await tester.tap(find.text('حسنًا'));
      await tester.pumpAndSettle();
      expect(find.text('الإشعارات مقفلة لسُبُل'), findsNothing);
    });

    testWidgets('"ليس الآن" hides the card and schedules nothing', (tester) async {
      final phone = FakeNotifier(allow: false);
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
      expect(find.text('كل يوم · 8:00 م'), findsOneWidget); // on from the first start
      expect(find.text('مقطع متوسط يوم الثلاثاء، ومقطع طويل يوم الجمعة، ومقطع قصير في باقي الأيام.'), findsOneWidget);

      await tester.tap(find.widgetWithText(SwitchListTile, 'مقطع اليوم'));
      await tester.pumpAndSettle();
      expect(find.text('كل يوم · 8:00 م'), findsNothing);
      expect(phone.of(ReminderPayload.daily), isEmpty);
      expect(phone.of(ReminderPayload.suggest), hasLength(2));
    });

    testWidgets('a blocked phone is explained on the reminders screen', (tester) async {
      final phone = FakeNotifier(allow: false);
      await tester.pumpWidget(wrap(const RemindersScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      expect(find.textContaining('الإشعارات مقفلة لسُبُل'), findsOneWidget);
    });

    testWidgets('notifications switched off while away: the open reminders screen says so on return',
        (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const HomeShell(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('التذكيرات'));
      await tester.pumpAndSettle();
      expect(find.textContaining('الإشعارات مقفلة لسُبُل'), findsNothing);

      phone.enabled = false; // the user went to the phone's settings and came back
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining('الإشعارات مقفلة لسُبُل'), findsOneWidget);
    });

    testWidgets('the reminders screen checks the phone when it opens', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const AbwabScreen(), backend: home(), notifier: phone));
      await tester.pumpAndSettle();
      phone.enabled = false;

      await tester.tap(find.byTooltip('التذكيرات'));
      await tester.pumpAndSettle();
      expect(find.textContaining('الإشعارات مقفلة لسُبُل'), findsOneWidget);
    });

    testWidgets('a daily reminder in a long bab: "next" goes on into the following page', (tester) async {
      final phone = FakeNotifier();
      final backend = home();
      backend.routes['GET /api/v1/babs/tazkiya/clips'] = (r) {
        final second = r.url.queryParameters['cursor'] == 'p2';
        return FakeBackend.json({
          'bab': babJson(9, 'tazkiya', 'تزكية النفس', clips: 3),
          'items': second ? [clipJson(3)] : [clipJson(1), clipJson(2)],
          'nextCursor': second ? null : 'p2',
        }, 200);
      };
      Future<void> tapNext(WidgetTester tester) async {
        final next = find.text('المقطع التالي');
        await tester.scrollUntilVisible(next, 200,
            scrollable: find.descendant(of: find.byType(ClipScreen), matching: find.byType(Scrollable)).first);
        // Built is not on screen: the list builds a little below the screen too (the Siraj clip page is taller).
        await tester.ensureVisible(next);
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.daily);
      await tester.pumpAndSettle();
      expect(find.text('مقطع 1'), findsWidgets);
      await tapNext(tester);
      expect(find.text('مقطع 2'), findsWidgets);
      await tapNext(tester);
      expect(find.text('مقطع 3'), findsWidgets);
      expect(backend.requests.where((r) => r.url.queryParameters['cursor'] == 'p2'), hasLength(1));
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

    testWidgets('a Friday reminder opens a long clip; a kind the bab lacks opens any clip', (tester) async {
      final phone = FakeNotifier();
      final backend = home();
      backend.routes['GET /api/v1/babs/tazkiya/clips'] = (r) {
        final items = switch (r.url.queryParameters['length']) {
          'long' => [clipJson(7, length: 'long')],
          'medium' => <Map<String, dynamic>>[],
          _ => [clipJson(1), clipJson(2)],
        };
        return FakeBackend.json(
            {'bab': babJson(9, 'tazkiya', 'تزكية النفس', clips: 3), 'items': items, 'nextCursor': null}, 200);
      };
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.dailyOf(ClipLength.long));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 7'), findsWidgets);

      Navigator.of(tester.element(find.byType(ClipScreen))).pop();
      await tester.pumpAndSettle();
      phone.tap(ReminderPayload.dailyOf(ClipLength.medium));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 1'), findsWidgets); // no medium clip yet: the next of any kind
      expect(backend.requests.where((r) => r.url.queryParameters['length'] == 'medium'), hasLength(1));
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
