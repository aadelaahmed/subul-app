import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subul/api/subul_api.dart';
import 'package:subul/app/home_shell.dart';
import 'package:subul/core/api_client.dart';
import 'package:subul/core/session.dart';
import 'package:subul/features/clip/clip_screen.dart';
import 'package:subul/models/models.dart';
import 'package:subul/notifications/reminder_config.dart';
import 'package:subul/notifications/reminders.dart';
import 'package:subul/notifications/reminder_card.dart';

import 'helpers.dart';

/// The daily reminder from a different bab each day, named in the notification (NEXT-TASKS N21).
void main() {
  /// The server's reminders with no fixed bab and the bab's name in the texts (the new defaults).
  Map<String, dynamic> randomJson({bool byLength = true, String? babSlug}) {
    final j = remindersJson(babSlug: babSlug, byLength: byLength);
    (j['daily'] as Map)['body'] = 'مقطع اليوم من باب {bab} في انتظارك';
    final lengths = j['dailyLengths'] as Map;
    lengths['shortBody'] = 'مقطع قصير لليوم من باب {bab} في انتظارك';
    lengths['mediumBody'] = 'منتصف الأسبوع: مقطع متوسط من باب {bab} في انتظارك';
    lengths['longBody'] = 'يوم الجمعة: مقطع طويل من باب {bab} تختم به أسبوعك';
    return j;
  }

  // الصبر and الشكر have every kind; التوبة only short clips; one bab is still empty.
  final babs = [
    babJson(1, 'sabr', 'الصبر', clips: 6, short: 4, medium: 1),
    babJson(2, 'tawba', 'التوبة', clips: 3, short: 3),
    babJson(3, 'shukr', 'الشكر', clips: 4, short: 2, medium: 1),
    babJson(4, 'empty', 'باب فارغ', clips: 0, short: 0),
  ];
  final names = {'sabr': 'الصبر', 'tawba': 'التوبة', 'shukr': 'الشكر'};

  group('payloads and words', () {
    test('a daily payload carries the bab it names', () {
      expect(ReminderPayload.dailyOf(ClipLength.short, bab: 'sabr'), 'daily.short:sabr');
      expect(ReminderPayload.dailyOf(null, bab: 'sabr'), 'daily:sabr');
      expect(ReminderPayload.kindOf('daily.long:sabr'), ClipLength.long);
      expect(ReminderPayload.kindOf('daily:sabr'), isNull);
      expect(ReminderPayload.babOf('daily.long:sabr'), 'sabr');
      expect(ReminderPayload.babOf('daily:sabr'), 'sabr');
      expect(ReminderPayload.babOf('daily.long'), isNull); // the weekly one: any bab
      expect(ReminderPayload.babOf('daily.long:'), isNull);
      expect(ReminderPayload.babOf(ReminderPayload.suggest), isNull);
      expect(ReminderPayload.isDaily('daily:sabr'), isTrue);
    });

    test('the text names the bab; without a name it says it in general words', () {
      final c = ReminderConfig.fromJson(randomJson());
      expect(c.randomBab, isTrue);
      expect(c.dailyBody(ClipLength.short, bab: 'الصبر'), 'مقطع قصير لليوم من باب الصبر في انتظارك');
      expect(c.dailyBody(ClipLength.long, bab: 'الشكر'), 'يوم الجمعة: مقطع طويل من باب الشكر تختم به أسبوعك');
      expect(c.dailyBody(ClipLength.short), ReminderConfig.generalDailyBody);
      // A text the admin wrote without {bab} is used as it is.
      expect(ReminderConfig.fromJson(remindersJson()).dailyBody(ClipLength.short, bab: 'الصبر'),
          'مقطع قصير لليوم من باب تزكية النفس في انتظارك');
      expect(ReminderConfig.fallback.randomBab, isTrue); // the first start offline: random too
    });

    test('the reminders screen says each day is a different bab, never "{bab}"', () {
      expect(dailyPlanText(ReminderConfig.fromJson(randomJson())),
          'مقطع متوسط يوم الثلاثاء، ومقطع طويل يوم الجمعة، ومقطع قصير في باقي الأيام، كل يوم من باب مختلف.');
      expect(dailyPlanText(ReminderConfig.fromJson(randomJson(byLength: false))), 'مقطع كل يوم من باب مختلف.');
      expect(dailyPlanText(ReminderConfig.fromJson(randomJson(byLength: false, babSlug: 'sabr'))),
          ReminderConfig.generalDailyBody);
    });
  });

  group('the plan', () {
    late FakeBackend backend;
    late FakeNotifier phone;
    late MemoryTokenStore store;
    // Saturday 12 Dec 2026, 9:00: today's 20:00 reminder is still ahead.
    final saturday = DateTime(2026, 12, 12, 9);

    Reminders make({DateTime? now, int seed = 1}) => Reminders(
          api: SubulApi(ApiClient(baseUrl: Uri.parse('http://localhost:8080'), httpClient: backend.client)),
          notifier: phone,
          store: store,
          clock: () => now ?? saturday,
          random: Random(seed),
        );

    Iterable<ScheduledReminder> planned() =>
        (phone.of(ReminderPayload.daily).where((r) => r.at != null).toList()..sort((a, b) => a.at!.compareTo(b.at!)));
    Iterable<ScheduledReminder> weekly() => phone.of(ReminderPayload.daily).where((r) => r.at == null);
    Map<DateTime, String?> babByDay() => {for (final r in planned()) r.at!: ReminderPayload.babOf(r.payload)};
    Bab bab(Map<String, dynamic> j) => Bab.fromJson(j);

    setUp(() {
      backend = FakeBackend()
        ..on('GET /api/v1/reminders', randomJson())
        ..on('GET /api/v1/babs', babs);
      phone = FakeNotifier();
      store = MemoryTokenStore();
    });

    test('30 days ahead, each naming a bab with clips of its kind, then the weekly one in general words', () async {
      await make().start();
      final days = planned().toList();
      expect(days, hasLength(Reminders.planDays));
      expect(days.first.at, DateTime(2026, 12, 12, 20)); // today: 20:00 is still ahead
      expect(days.last.at, DateTime(2027, 1, 10, 20));
      expect(phone.scheduled.keys.where((id) => id >= Reminders.plannedIdBase),
          [for (var n = 0; n < 30; n++) Reminders.plannedIdBase + n]);
      for (final d in days) {
        final slug = ReminderPayload.babOf(d.payload)!;
        final kind = ReminderPayload.kindOf(d.payload);
        expect(bab(babs.firstWhere((b) => b['slug'] == slug)).countOf(kind), greaterThan(0), reason: d.payload);
        expect(d.body, contains('باب ${names[slug]}'));
        if (d.at!.weekday == DateTime.tuesday) expect(d.body, contains('متوسط'));
        if (d.at!.weekday == DateTime.friday) expect(d.body, contains('طويل'));
      }
      // التوبة has only short clips: never on a Tuesday (medium) or a Friday (long).
      expect(days.where((d) => d.at!.weekday == DateTime.tuesday || d.at!.weekday == DateTime.friday)
          .map((d) => ReminderPayload.babOf(d.payload)), isNot(contains('tawba')));

      final after = weekly().toList();
      expect(after, hasLength(7));
      expect(after.every((r) => r.from == DateTime(2027, 1, 11)), isTrue); // only after the 30 days
      expect(after.every((r) => r.body == ReminderConfig.generalDailyBody), isTrue);
      expect(after.every((r) => ReminderPayload.babOf(r.payload) == null), isTrue);
      expect(phone.of(ReminderPayload.suggest), hasLength(2));
    });

    test('never the same bab two days running', () async {
      for (final seed in [1, 2, 3, 4, 5]) {
        phone.scheduled.clear();
        store = MemoryTokenStore();
        await make(seed: seed).start();
        final slugs = babByDay().values.toList();
        for (var i = 1; i < slugs.length; i++) {
          expect(slugs[i], isNot(slugs[i - 1]), reason: 'seed $seed, day $i');
        }
      }
    });

    test('with many abwab, a bab comes back only after a week', () async {
      backend.on('GET /api/v1/babs', [
        for (var i = 1; i <= 10; i++) babJson(i, 'b$i', 'باب $i', clips: 9, short: 3, medium: 3),
      ]);
      await make().start();
      final slugs = babByDay().values.toList();
      for (var i = 0; i + 8 <= slugs.length; i++) {
        expect(slugs.sublist(i, i + 8).toSet(), hasLength(8), reason: 'days ${i + 1} to ${i + 8}');
      }
    });

    test('opened again: the planned days keep their bab; a bab that lost its clips is replaced', () async {
      await make().start();
      final first = babByDay();

      await make(now: saturday.add(const Duration(hours: 2)), seed: 99).start();
      expect(babByDay(), first);

      backend.on('GET /api/v1/babs', [
        babJson(1, 'sabr', 'الصبر', clips: 6, short: 4, medium: 1),
        babJson(2, 'tawba', 'التوبة', clips: 0, short: 0),
        babJson(3, 'shukr', 'الشكر', clips: 4, short: 2, medium: 1),
      ]);
      await make(now: saturday.add(const Duration(hours: 3)), seed: 7).start();
      final again = babByDay();
      expect(again.values, isNot(contains('tawba')));
      for (final day in first.keys.where((d) => first[d] != 'tawba')) {
        expect(again[day], first[day], reason: '$day kept its bab');
      }
    });

    test('the next day: today is done, the plan reaches 30 days ahead again', () async {
      await make().start();
      final first = babByDay();
      await make(now: DateTime(2026, 12, 13, 9)).start();
      final next = babByDay();
      expect(next.keys.first, DateTime(2026, 12, 13, 20));
      expect(next.keys.last, DateTime(2027, 1, 11, 20));
      expect(next[DateTime(2026, 12, 13, 20)], first[DateTime(2026, 12, 13, 20)]);
      expect(next[DateTime(2026, 12, 13, 20)], isNot(first[DateTime(2026, 12, 12, 20)]));
    });

    test('after 20:00 the plan starts tomorrow', () async {
      await make(now: DateTime(2026, 12, 12, 21)).start();
      expect(planned().first.at, DateTime(2026, 12, 13, 20));
      expect(planned(), hasLength(30));
    });

    test('only the days the server picked get a reminder', () async {
      final j = randomJson();
      (j['daily'] as Map)['days'] = [5];
      backend.on('GET /api/v1/reminders', j);
      await make().start();
      expect(planned().every((r) => r.at!.weekday == DateTime.friday), isTrue);
      expect(planned(), hasLength(4)); // the Fridays among the next 30 days
      expect(weekly().single.weekday, DateTime.friday);
    });

    test('one bab with clips: it comes every day', () async {
      backend.on('GET /api/v1/babs', [babJson(1, 'sabr', 'الصبر', clips: 2, short: 2), babs.last]);
      await make().start();
      expect(babByDay().values.toSet(), {'sabr'}); // no long or medium clips: any of its clips
      expect(planned(), hasLength(30));
    });

    test('no abwab read yet (offline the first time): the weekly reminder in general words, from today', () async {
      backend.fail('GET /api/v1/babs', 503);
      await make().start();
      expect(planned(), isEmpty);
      expect(weekly(), hasLength(7));
      expect(weekly().every((r) => r.from == null && r.body == ReminderConfig.generalDailyBody), isTrue);
    });

    test('no bab has clips yet: the same', () async {
      backend.on('GET /api/v1/babs', [babs.last]);
      await make().start();
      expect(planned(), isEmpty);
      expect(weekly(), hasLength(7));
    });

    test('offline later: the abwab read last time plan the new days', () async {
      await make().start();
      backend.fail('GET /api/v1/babs', 503);
      backend.fail('GET /api/v1/reminders', 503);
      await make(now: DateTime(2026, 12, 20, 9)).start();
      expect(planned(), hasLength(30));
      expect(planned().last.at, DateTime(2027, 1, 18, 20));
    });

    test('the server names one bab again: the weekly reminder from it, with its name', () async {
      await make().start();
      backend.on('GET /api/v1/reminders', randomJson(babSlug: 'sabr'));
      await make(now: saturday.add(const Duration(hours: 1))).start();
      expect(planned(), isEmpty);
      expect(weekly(), hasLength(7));
      expect(weekly().every((r) => r.body.contains('باب الصبر') && r.from == null), isTrue);
    });

    test('the server switches the daily reminder off: nothing planned; on again: planned', () async {
      final r = make();
      await r.start();
      final off = randomJson();
      (off['daily'] as Map)['enabled'] = false;
      backend.on('GET /api/v1/reminders', off);
      await r.refresh();
      expect(phone.of(ReminderPayload.daily), isEmpty);
      backend.on('GET /api/v1/reminders', randomJson());
      await r.refresh();
      expect(planned(), hasLength(30));
    });

    test('the server moves the time: every planned day moves (users no longer choose it, N26)', () async {
      final r = make();
      await r.start();
      final early = randomJson();
      (early['daily'] as Map)['time'] = '07:30';
      backend.on('GET /api/v1/reminders', early);
      await r.refresh();
      expect(planned().every((d) => d.at!.hour == 7 && d.at!.minute == 30), isTrue);
      expect(planned().first.at, DateTime(2026, 12, 13, 7, 30)); // 7:30 today has passed
    });

    test('each bab keeps its own place in its clips', () async {
      final r = make();
      await r.start();
      Future<BabClips> Function(String?) pagesOf(String slug, List<int> ids) => (_) async => BabClips(
            bab: Bab.fromJson(babJson(1, slug, names[slug]!, clips: ids.length)),
            items: [for (final id in ids) Clip.fromJson(clipJson(id))],
          );
      Future<int> next(String slug, List<int> ids) async {
        final pick = await r.nextDailyClip(pagesOf(slug, ids), kind: ClipLength.short, bab: slug);
        return pick!.clips[pick.index].id;
      }

      expect(await next('sabr', [1, 2, 3]), 1);
      expect(await next('tawba', [7, 8]), 7);
      expect(await next('sabr', [1, 2, 3]), 2);
      expect(await next('tawba', [7, 8]), 8);
    });
  });

  group('a tap', () {
    FakeBackend home(List<Map<String, dynamic>> abwab) {
      final b = FakeBackend()
        ..on('GET /api/v1/reminders', randomJson())
        ..on('GET /api/v1/babs', abwab);
      for (final (slug, ids) in [('sabr', [1, 2]), ('tawba', [7, 8])]) {
        b.on('GET /api/v1/babs/$slug/clips', {
          'bab': babJson(1, slug, names[slug]!, clips: ids.length),
          'items': [for (final id in ids) clipJson(id)],
          'nextCursor': null,
        });
      }
      return b;
    }

    Future<void> back(WidgetTester tester) async {
      Navigator.of(tester.element(find.byType(ClipScreen))).pop();
      await tester.pumpAndSettle();
    }

    testWidgets('opens the next clip of the bab the notification named, each bab in its own order', (tester) async {
      final phone = FakeNotifier();
      final backend = home(babs);
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.dailyOf(ClipLength.short, bab: 'sabr'));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 1'), findsWidgets);
      await back(tester);

      phone.tap(ReminderPayload.dailyOf(ClipLength.short, bab: 'tawba'));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 7'), findsWidgets); // tawba's first, not sabr's place
      await back(tester);

      phone.tap(ReminderPayload.dailyOf(ClipLength.short, bab: 'sabr'));
      await tester.pumpAndSettle();
      expect(find.text('مقطع 2'), findsWidgets);
      expect(backend.count('GET /api/v1/babs/sabr/clips'), greaterThan(0));
    });

    testWidgets('the weekly one names no bab: it opens a bab that has clips', (tester) async {
      final phone = FakeNotifier();
      final backend = home([babJson(1, 'sabr', 'الصبر', clips: 2, short: 2), babs.last]);
      await tester.pumpWidget(wrap(const HomeShell(), backend: backend, notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.dailyOf(ClipLength.short));
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsOneWidget);
      expect(find.text('مقطع 1'), findsWidgets);
    });

    testWidgets('no bab has clips: a short message, the app stays on home', (tester) async {
      final phone = FakeNotifier();
      await tester.pumpWidget(wrap(const HomeShell(), backend: home([babs.last]), notifier: phone));
      await tester.pumpAndSettle();

      phone.tap(ReminderPayload.dailyOf(ClipLength.short));
      await tester.pumpAndSettle();
      expect(find.byType(ClipScreen), findsNothing);
      expect(find.text('لا مقاطع في الأبواب بعد.'), findsOneWidget);
    });
  });
}
