import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random, max, min;

import 'package:flutter/foundation.dart';

import '../api/subul_api.dart';
import '../core/session.dart' show TokenStore;
import '../models/models.dart';
import 'notifier.dart';
import 'reminder_config.dart';

/// What a notification tap asks the app to open.
abstract final class ReminderPayload {
  /// The next clip of the daily bab, of any length.
  static const daily = 'daily';

  /// The suggest form.
  static const suggest = 'suggest';

  /// The daily reminder of a day with a [kind] of clip: "daily.short", "daily.medium", "daily.long";
  /// with the [bab] it names after a colon: "daily.short:sabr" (N21).
  static String dailyOf(ClipLength? kind, {String? bab}) =>
      '${kind == null ? daily : '$daily.${kind.name}'}${bab == null ? '' : ':$bab'}';

  static bool isDaily(String payload) =>
      payload == daily || payload.startsWith('$daily.') || payload.startsWith('$daily:');

  /// The kind a daily payload asks for; null for "daily" (and anything unknown).
  static ClipLength? kindOf(String payload) {
    final head = payload.split(':').first;
    for (final k in ClipLength.values) {
      if (head == dailyOf(k)) return k;
    }
    return null;
  }

  /// The bab a daily payload names; null when it names none (the weekly reminder: any bab).
  static String? babOf(String payload) {
    final at = payload.indexOf(':');
    if (!isDaily(payload) || at < 0 || at == payload.length - 1) return null;
    return payload.substring(at + 1);
  }
}

/// The two reminders, scheduled on the phone:
///
/// * **daily**: a clip every day: short on most days, medium mid-week (Tuesday), long at the end of the
///   week (Friday), as the server's [DailyLengths] say. From a different bab each day, named in the
///   notification (N21): the next [planDays] days are planned ahead ([dailyPlan]) and scheduled one by
///   one, then the weekly reminder goes on with general wording until the app opens again. A server
///   that names one bab ([ReminderSpec.babSlug]) gets the weekly reminder from that bab only;
/// * **suggest**: on a couple of days a week, an invitation to suggest a clip that helped you.
///
/// The server decides the wording, days and default time ([ReminderConfig]); the user may switch each
/// one off or move it to another time. Both are on from the first start, which asks the phone for
/// permission straight away. If the user refuses, the home card ([shouldAsk]) offers to turn them on.
class Reminders extends ChangeNotifier {
  Reminders({
    required SubulApi api,
    required Notifier notifier,
    required TokenStore store,
    DateTime Function()? clock,
    Random? random,
  })  : _api = api,
        _notifier = notifier,
        _store = store,
        _now = clock ?? DateTime.now,
        _random = random ?? Random();

  final SubulApi _api;
  final Notifier _notifier;
  final TokenStore _store;
  final DateTime Function() _now;
  final Random _random;

  /// How long the server's reminder settings are trusted before the app asks again on resume.
  static const refreshEvery = Duration(hours: 24);

  static const _kAnswered = 'reminders.answered';
  static const _kAsked = 'reminders.asked';
  static const _kCardDismissed = 'reminders.card.dismissed';
  static const _kDailyOn = 'reminders.daily.on';
  static const _kDailyTime = 'reminders.daily.time';
  static const _kSuggestOn = 'reminders.suggest.on';
  static const _kSuggestTime = 'reminders.suggest.time';
  static const _kConfig = 'reminders.config';
  static const _kDailyIndex = 'reminders.daily.index';
  static const _kDailyLastId = 'reminders.daily.lastId';
  static const _kFetchedAt = 'reminders.config.fetchedAt';
  static const _kBabs = 'reminders.babs';
  static const _kDailyPlan = 'reminders.daily.plan';

  /// How many days of daily reminders are planned ahead, each naming its bab. 30 one-off notifications,
  /// the 7 weekly ones after them and the suggest ones stay well under iOS's 64 waiting notifications.
  static const planDays = 30;

  /// A bab comes back at most once in this many planned days (fewer when there are fewer abwab).
  static const _spread = 7;

  /// Notification ids: 1000 + weekday for the weekly daily one, 2000 + weekday for the suggest one,
  /// 3000 + n for the n-th planned day.
  static const dailyIdBase = 1000;
  static const suggestIdBase = 2000;
  static const plannedIdBase = 3000;
  static final allIds = [
    for (var d = 1; d <= 7; d++) ...[dailyIdBase + d, suggestIdBase + d],
    for (var n = 0; n < planDays; n++) plannedIdBase + n,
  ];

  ReminderConfig _config = ReminderConfig.fallback;
  List<Bab> _babs = const [];
  List<DailyBab> _dailyPlan = const [];
  bool _answered = false;
  bool _asked = false;
  bool _cardDismissed = false;
  bool _askedAgain = false;
  bool _dailyOn = true;
  bool _suggestOn = true;
  (int, int)? _dailyTime;
  (int, int)? _suggestTime;
  bool? _permission;
  DateTime? _fetchedAt;
  bool _loaded = false;

  /// The payload of the last tapped reminder, until the app has opened what it asks for (then it
  /// sets this back to null). A ValueNotifier so a tap that arrives before the home screen is built
  /// (the app was started by the notification) still gets handled.
  final ValueNotifier<String?> tapped = ValueNotifier(null);

  ReminderConfig get config => _config;
  bool get supported => _notifier.supported;

  /// The bab of each planned day, oldest first (a few past days are kept so a bab doesn't come right back).
  List<DailyBab> get dailyPlan => _dailyPlan;

  /// The user answered the home card, or changed a switch in the reminders screen.
  bool get answered => _answered;

  /// Show the home card: a reminder is on but the phone refused notifications, and the user has not
  /// said "not now" (or "OK" to the explanation after a second refusal).
  bool get shouldAsk =>
      _loaded && supported && _config.anyEnabled && (dailyOn || suggestOn) && _permission == false && !_cardDismissed;

  /// "Yes" on the card was refused again: the phone no longer shows its dialog (Android stops after two
  /// refusals), so the card explains where to switch notifications on instead.
  bool get askedAgain => _askedAgain;

  bool get dailyOn => _dailyOn;
  bool get suggestOn => _suggestOn;

  /// False once the phone said no to notifications, or they were switched off in its settings;
  /// null until we know.
  bool? get permission => _permission;

  /// A reminder is on but the phone will not show it: the screen explains how to fix that.
  bool get blocked => _permission == false && (dailyOn || suggestOn);

  (int, int) get dailyTime => _dailyTime ?? (_config.daily.hour, _config.daily.minute);
  (int, int) get suggestTime => _suggestTime ?? (_config.suggest.hour, _config.suggest.minute);

  /// Loads the user's choices and the last known server settings, sets up notifications, notes a
  /// notification that started the app, then refreshes the settings from the server.
  Future<void> start() async {
    await _load();
    _loaded = true;
    notifyListeners();
    if (!supported) return;
    try {
      await _notifier.init(onTap: (payload) => tapped.value = payload);
      final launch = await _notifier.launchPayload();
      if (launch != null) tapped.value = launch;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
      return;
    }
    if (!_asked && (_dailyOn || _suggestOn)) {
      // First start: reminders are on, so ask the phone now, once. A refusal shows the home card.
      _asked = true;
      await _store.write(_kAsked, 'true');
      _permission = await _ask();
      notifyListeners();
    } else {
      await checkPermission();
    }
    await refresh();
  }

  /// The app came back to the front: the user may have changed the phone's notification settings
  /// meanwhile, and the server's wording may have changed (asked again at most once a day).
  Future<void> resumed() async {
    if (!_loaded || !supported) return;
    await checkPermission();
    final last = _fetchedAt;
    if (last == null || _now().difference(last) >= refreshEvery) await refresh();
  }

  /// Asks the phone whether notifications are allowed now, without a dialog: switched off (or back on)
  /// in its settings since we asked. Only once we have asked, so nothing looks blocked before that.
  Future<void> checkPermission() async {
    if (!supported || !_asked) return;
    final bool? enabled;
    try {
      enabled = await _notifier.notificationsEnabled();
    } catch (_) {
      return;
    }
    if (enabled == null || enabled == _permission) return;
    _permission = enabled;
    notifyListeners();
  }

  /// Fetches the wording/days/time from the server and reschedules. Offline: keeps what we had.
  Future<void> refresh() async {
    try {
      final fresh = await _api.reminders();
      _config = fresh;
      _fetchedAt = _now();
      await _store.write(_kConfig, jsonEncode(fresh.toJson()));
      await _store.write(_kFetchedAt, _fetchedAt!.toIso8601String());
      notifyListeners();
    } catch (_) {
      // Offline or an old server: the cached (or built-in) settings still work.
    }
    await _readBabs();
    await _reschedule();
  }

  /// The abwab the daily reminder picks from (and names), kept for the days the app starts offline.
  Future<void> _readBabs() async {
    try {
      _babs = await _api.babs();
      await _store.write(_kBabs, jsonEncode([for (final b in _babs) _babJson(b)]));
    } catch (_) {
      // Offline: the abwab read last time (or none yet: the weekly reminder in general words).
    }
  }

  static Map<String, dynamic> _babJson(Bab b) => {
        'id': b.id,
        'slug': b.slug,
        'name': b.name,
        'clipCount': b.clipCount,
        'shortCount': b.shortCount,
        'mediumCount': b.mediumCount,
        'longCount': b.longCount,
      };

  /// The home card's answer. Yes asks the phone again and keeps both reminders on; if the phone still
  /// refuses, the card says where to allow notifications ([askedAgain]). "Not now" switches both off:
  /// the user can turn them on again from the bell.
  Future<void> answer(bool yes) async {
    if (yes) {
      _permission = await _ask();
      _askedAgain = _permission == false;
    } else {
      _cardDismissed = true;
    }
    _answered = true;
    _dailyOn = yes;
    _suggestOn = yes;
    await _save();
    notifyListeners();
    await _reschedule();
  }

  /// "OK" under the explanation shown after a second refusal: the card goes away for good.
  Future<void> dismissCard() async {
    _cardDismissed = true;
    await _save();
    notifyListeners();
  }

  Future<void> setDailyOn(bool on) => _set(() => _dailyOn = on, askFirst: on);

  Future<void> setSuggestOn(bool on) => _set(() => _suggestOn = on, askFirst: on);

  Future<void> setDailyTime(int hour, int minute) => _set(() => _dailyTime = (hour, minute));

  Future<void> setSuggestTime(int hour, int minute) => _set(() => _suggestTime = (hour, minute));

  /// The clip a daily reminder opens: the one after the clip opened last time, reading the bab page by
  /// page so every clip gets its turn however long the bab grows; after the last one, the first again.
  /// If the last clip is gone (hidden or deleted), it goes on from the same position instead.
  /// Each [kind] keeps its own place, so short, medium and long clips each go round in order
  /// ([loadPage] should return only clips of that kind), and so does each [bab]. Null when there are no clips.
  Future<DailyClip?> nextDailyClip(
    Future<BabClips> Function(String? cursor) loadPage, {
    ClipLength? kind,
    String? bab,
  }) async {
    final suffix = '${bab == null ? '' : '.$bab'}${kind == null ? '' : '.${kind.name}'}';
    final indexKey = '$_kDailyIndex$suffix';
    final lastKey = '$_kDailyLastId$suffix';
    final dailyIndex = int.tryParse(await _store.read(indexKey) ?? '') ?? 0;
    final clips = <Clip>[];
    final lastId = int.tryParse(await _store.read(lastKey) ?? '');
    late Bab read;
    String? cursor;
    var lastAt = -1;
    int? pick;
    do {
      final page = await loadPage(cursor);
      read = page.bab;
      clips.addAll(page.items);
      cursor = page.nextCursor;
      if (lastId != null && lastAt < 0) lastAt = clips.indexWhere((c) => c.id == lastId);
      if (lastAt >= 0 && lastAt + 1 < clips.length) {
        pick = lastAt + 1;
      } else if (lastId == null && dailyIndex < clips.length) {
        pick = dailyIndex; // no clip remembered yet (or an older app version): by position
      }
    } while (pick == null && cursor != null);
    if (clips.isEmpty) return null;
    // After the last clip: the first again. The last clip gone: the clip now in its place (the ones after
    // it moved up by one). Nothing remembered: the saved position.
    pick ??= lastAt >= 0 ? 0 : (lastId != null ? max(0, dailyIndex - 1) : dailyIndex) % clips.length;
    await _store.write(lastKey, '${clips[pick].id}');
    await _store.write(indexKey, '${pick + 1}');
    return DailyClip(bab: read, clips: clips, index: pick, nextCursor: cursor);
  }

  /// The bab a daily reminder that names none opens (the weekly one after the planned days): the
  /// server's bab, or one picked now as for a planned day. Null when no bab has clips (or offline with
  /// no abwab read yet).
  Future<String?> babForTap(ClipLength? kind) async {
    final fixed = _config.daily.babSlug;
    if (fixed != null) return fixed;
    if (_babs.isEmpty) await _readBabs();
    return _pickBab(kind, recent: [for (final d in _dailyPlan) d.slug])?.slug;
  }

  /// What would be scheduled now: one entry per notification. Pure, for tests and the settings screen.
  /// The daily one carries the kind of clip for its day (and the bab it names) in the payload, and its
  /// own text.
  List<PlannedReminder> plan() {
    final daily = _dailyOn && _config.daily.enabled;
    final start = _firstDailyDay();
    final planned = daily && _config.randomBab
        ? [for (final d in _dailyPlan) if (!d.day.isBefore(start)) d].take(planDays).toList()
        : const <DailyBab>[];
    final fixed = _config.daily.babSlug;
    final fixedName = fixed == null ? null : _babs.where((b) => b.slug == fixed).firstOrNull?.name;
    return [
      for (final (n, d) in planned.indexed)
        PlannedReminder(
          id: plannedIdBase + n,
          channel: ReminderPayload.daily,
          payload: ReminderPayload.dailyOf(_config.dailyKindOn(d.day.weekday), bab: d.slug),
          title: _config.daily.title,
          body: _config.dailyBody(_config.dailyKindOn(d.day.weekday), bab: d.name),
          weekday: d.day.weekday,
          time: dailyTime,
          date: d.day,
        ),
      if (daily)
        for (final day in _config.daily.days)
          PlannedReminder(
            id: dailyIdBase + day,
            channel: ReminderPayload.daily,
            payload: ReminderPayload.dailyOf(_config.dailyKindOn(day)),
            title: _config.daily.title,
            body: _config.dailyBody(_config.dailyKindOn(day), bab: fixedName),
            weekday: day,
            time: dailyTime,
            // After the planned days (the app not opened for a while), in general words.
            from: planned.isEmpty ? null : DateTime(start.year, start.month, start.day + planDays),
          ),
      if (_suggestOn && _config.suggest.enabled)
        for (final day in _config.suggest.days)
          PlannedReminder(
            id: suggestIdBase + day,
            channel: ReminderPayload.suggest,
            payload: ReminderPayload.suggest,
            title: _config.suggest.title,
            body: _config.suggest.body,
            weekday: day,
            time: suggestTime,
          ),
    ];
  }

  /// The first day a daily reminder can still come: today if its time is still ahead, else tomorrow.
  DateTime _firstDailyDay() {
    final now = _now();
    final (h, m) = dailyTime;
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(now.year, now.month, now.day, h, m).isAfter(now)
        ? today
        : DateTime(today.year, today.month, today.day + 1);
  }

  /// Gives each of the next [planDays] reminder days a bab, with clips of that day's kind. A day already
  /// planned keeps its bab while that bab still has such clips, so the plan doesn't change every time
  /// the app opens. A new pick skips the abwab of the last [_spread] days (as many as the abwab allow)
  /// and the next planned day's. Only with a different bab each day, and once the abwab are known.
  Future<void> _updateDailyPlan() async {
    if (!_dailyOn || !_config.daily.enabled || !_config.randomBab) return;
    final start = _firstDailyDay();
    final past = [for (final d in _dailyPlan) if (d.day.isBefore(start)) d];
    final history = past.sublist(max(0, past.length - _spread));
    final old = {for (final d in _dailyPlan) _dayKey(d.day): d};
    final bySlug = {for (final b in _babs) b.slug: b};
    final next = <DailyBab>[];
    for (var i = 0; i < planDays; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      if (!_config.daily.days.contains(day.weekday)) continue;
      final kind = _config.dailyKindOn(day.weekday);
      final kept = bySlug[old[_dayKey(day)]?.slug];
      if (kept != null && kept.countOf(kind) > 0) {
        next.add(DailyBab(day: day, slug: kept.slug, name: kept.name));
        continue;
      }
      final following = old[_dayKey(DateTime(day.year, day.month, day.day + 1))]?.slug;
      final picked = _pickBab(kind, recent: [for (final d in [...history, ...next]) d.slug], avoid: following);
      if (picked == null) break; // no bab has clips: the weekly reminder in general words
      next.add(DailyBab(day: day, slug: picked.slug, name: picked.name));
    }
    _dailyPlan = [...history, ...next];
    await _store.write(_kDailyPlan, jsonEncode([for (final d in _dailyPlan) d.toJson()]));
  }

  /// A bab at random among those with clips of [kind] (any clips when none has that kind), skipping the
  /// last abwab in [recent] (oldest first) and [avoid] while others are left.
  Bab? _pickBab(ClipLength? kind, {required List<String> recent, String? avoid}) {
    var pool = [for (final b in _babs) if (b.countOf(kind) > 0) b];
    if (pool.isEmpty) pool = [for (final b in _babs) if (b.clipCount > 0) b];
    if (pool.isEmpty) return null;
    final skip = recent.reversed.take(min(pool.length - 1, _spread)).toSet();
    var choices = [for (final b in pool) if (!skip.contains(b.slug) && b.slug != avoid) b];
    if (choices.isEmpty) choices = [for (final b in pool) if (!skip.contains(b.slug)) b];
    if (choices.isEmpty) choices = pool;
    return choices[_random.nextInt(choices.length)];
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  Future<void> _set(void Function() change, {bool askFirst = false}) async {
    if (askFirst && _permission != true) {
      _permission = await _ask();
      if (!_asked) {
        _asked = true;
        await _store.write(_kAsked, 'true');
      }
    }
    _answered = true;
    change();
    await _save();
    notifyListeners();
    await _reschedule();
  }

  Future<bool> _ask() async {
    try {
      return await _notifier.requestPermission();
    } catch (_) {
      return false;
    }
  }

  Future<void> _reschedule() async {
    if (!supported) return;
    try {
      await _updateDailyPlan();
      await _notifier.cancel(allIds);
      for (final p in plan()) {
        final date = p.date;
        if (date != null) {
          await _notifier.scheduleOnce(
            id: p.id,
            channel: p.channel,
            title: p.title,
            body: p.body,
            at: DateTime(date.year, date.month, date.day, p.time.$1, p.time.$2),
            payload: p.payload,
          );
          continue;
        }
        await _notifier.scheduleWeekly(
          id: p.id,
          channel: p.channel,
          title: p.title,
          body: p.body,
          weekday: p.weekday,
          hour: p.time.$1,
          minute: p.time.$2,
          payload: p.payload,
          from: p.from,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }

  Future<void> _load() async {
    _answered = await _store.read(_kAnswered) == 'true';
    // A user who answered the old opt-in card was already asked by the phone.
    _asked = _answered || await _store.read(_kAsked) == 'true';
    _cardDismissed = await _store.read(_kCardDismissed) == 'true';
    _dailyOn = await _store.read(_kDailyOn) != 'false';
    _suggestOn = await _store.read(_kSuggestOn) != 'false';
    _dailyTime = parseTime(await _store.read(_kDailyTime));
    _suggestTime = parseTime(await _store.read(_kSuggestTime));
    _fetchedAt = DateTime.tryParse(await _store.read(_kFetchedAt) ?? '');
    final cached = await _store.read(_kConfig);
    if (cached != null) {
      try {
        _config = ReminderConfig.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        // A cache from an older app version: ignore it, the server answers again soon.
      }
    }
    try {
      final babs = await _store.read(_kBabs);
      if (babs != null) {
        _babs = [for (final b in jsonDecode(babs) as List) Bab.fromJson(b as Map<String, dynamic>)];
      }
      final plan = await _store.read(_kDailyPlan);
      if (plan != null) {
        _dailyPlan = (jsonDecode(plan) as List)
            .map((d) => DailyBab.fromJson(d as Map<String, dynamic>))
            .whereType<DailyBab>()
            .toList();
      }
    } catch (_) {
      // Unreadable: planned again from the abwab the server sends.
    }
  }

  Future<void> _save() async {
    await _store.write(_kAnswered, '$_answered');
    await _store.write(_kCardDismissed, '$_cardDismissed');
    await _store.write(_kDailyOn, '$_dailyOn');
    await _store.write(_kSuggestOn, '$_suggestOn');
    await _writeTime(_kDailyTime, _dailyTime);
    await _writeTime(_kSuggestTime, _suggestTime);
  }

  Future<void> _writeTime(String key, (int, int)? time) =>
      time == null ? _store.delete(key) : _store.write(key, formatTime(time.$1, time.$2));

  @override
  void dispose() {
    tapped.dispose();
    super.dispose();
  }
}

/// One weekly notification: which reminder, what it says and opens, on which day, at what time.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.channel,
    required this.payload,
    required this.title,
    required this.body,
    required this.weekday,
    required this.time,
    this.date,
    this.from,
  });

  final int id;

  /// Set for a planned day: shown once, on this date. Null: every week on [weekday].
  final DateTime? date;

  /// A weekly one starts on or after this day (after the planned days); null: right away.
  final DateTime? from;

  /// The phone's notification channel: "daily" or "suggest".
  final String channel;

  /// What a tap opens: [ReminderPayload].
  final String payload;
  final String title;
  final String body;
  final int weekday;
  final (int, int) time;
}

/// One planned day of the daily reminder and the bab it names (N21).
class DailyBab {
  const DailyBab({required this.day, required this.slug, required this.name});

  /// The date (midnight, phone time).
  final DateTime day;
  final String slug;
  final String name;

  Map<String, dynamic> toJson() => {'day': '${day.year}-${day.month}-${day.day}', 'slug': slug, 'name': name};

  /// Null for anything unreadable.
  static DailyBab? fromJson(Map<String, dynamic> j) {
    final parts = (j['day'] as String? ?? '').split('-').map(int.tryParse).toList();
    final slug = j['slug'];
    final name = j['name'];
    if (parts.length != 3 || parts.contains(null) || slug is! String || name is! String) return null;
    return DailyBab(day: DateTime(parts[0]!, parts[1]!, parts[2]!), slug: slug, name: name);
  }
}

/// What a daily reminder opens: the clips read so far, which one to show, and where the bab goes on.
class DailyClip {
  DailyClip({required this.bab, required this.clips, required this.index, this.nextCursor});

  final Bab bab;

  /// Growable: the clip screen's "next" appends the following pages to it.
  final List<Clip> clips;
  final int index;
  final String? nextCursor;
}
