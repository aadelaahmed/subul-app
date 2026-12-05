import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';

import '../api/subul_api.dart';
import '../core/session.dart' show TokenStore;
import '../models/models.dart';
import 'notifier.dart';
import 'reminder_config.dart';

/// What a notification tap asks the app to open.
abstract final class ReminderPayload {
  /// The next clip of the daily bab.
  static const daily = 'daily';

  /// The suggest form.
  static const suggest = 'suggest';
}

/// The two reminders, scheduled on the phone:
///
/// * **daily**: a short clip from one bab (تزكية النفس by default) every day;
/// * **suggest**: on a couple of days a week, an invitation to suggest a clip that helped you.
///
/// The server decides the wording, days and default time ([ReminderConfig]); the user decides whether
/// each one is on and may move it to another time. Nothing is scheduled until the user has answered the
/// opt-in card ([answered]), so the first thing a new user sees is never an OS permission dialog.
class Reminders extends ChangeNotifier {
  Reminders({
    required SubulApi api,
    required Notifier notifier,
    required TokenStore store,
    DateTime Function()? clock,
  })  : _api = api,
        _notifier = notifier,
        _store = store,
        _now = clock ?? DateTime.now;

  final SubulApi _api;
  final Notifier _notifier;
  final TokenStore _store;
  final DateTime Function() _now;

  /// How long the server's reminder settings are trusted before the app asks again on resume.
  static const refreshEvery = Duration(hours: 24);

  static const _kAnswered = 'reminders.answered';
  static const _kDailyOn = 'reminders.daily.on';
  static const _kDailyTime = 'reminders.daily.time';
  static const _kSuggestOn = 'reminders.suggest.on';
  static const _kSuggestTime = 'reminders.suggest.time';
  static const _kConfig = 'reminders.config';
  static const _kDailyIndex = 'reminders.daily.index';
  static const _kDailyLastId = 'reminders.daily.lastId';
  static const _kFetchedAt = 'reminders.config.fetchedAt';

  /// Notification ids: 1000 + weekday for the daily one, 2000 + weekday for the suggest one.
  static const dailyIdBase = 1000;
  static const suggestIdBase = 2000;
  static final allIds = [for (var d = 1; d <= 7; d++) ...[dailyIdBase + d, suggestIdBase + d]];

  ReminderConfig _config = ReminderConfig.fallback;
  bool _answered = false;
  bool _dailyOn = true;
  bool _suggestOn = true;
  (int, int)? _dailyTime;
  (int, int)? _suggestTime;
  bool? _permission;
  int _dailyIndex = 0;
  int? _dailyLastId;
  DateTime? _fetchedAt;
  bool _loaded = false;

  /// The payload of the last tapped reminder, until the app has opened what it asks for (then it
  /// sets this back to null). A ValueNotifier so a tap that arrives before the home screen is built
  /// (the app was started by the notification) still gets handled.
  final ValueNotifier<String?> tapped = ValueNotifier(null);

  ReminderConfig get config => _config;
  bool get supported => _notifier.supported;

  /// The user answered the opt-in card, or changed a switch in the reminders screen.
  bool get answered => _answered;

  /// Show the opt-in card on the home screen.
  bool get shouldAsk => _loaded && supported && !_answered && _config.anyEnabled;

  bool get dailyOn => _answered && _dailyOn;
  bool get suggestOn => _answered && _suggestOn;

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
    await checkPermission();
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
  /// in its settings since we asked. Only after the user answered, so a new user never sees the
  /// "blocked" banner for a permission we have not asked for yet.
  Future<void> checkPermission() async {
    if (!supported || !_answered) return;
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
    await _reschedule();
  }

  /// The opt-in card's answer. Yes asks the phone for permission and turns both reminders on.
  Future<void> answer(bool yes) async {
    if (yes) _permission = await _ask();
    _answered = true;
    _dailyOn = yes;
    _suggestOn = yes;
    await _save();
    notifyListeners();
    await _reschedule();
  }

  Future<void> setDailyOn(bool on) => _set(() => _dailyOn = on, askFirst: on);

  Future<void> setSuggestOn(bool on) => _set(() => _suggestOn = on, askFirst: on);

  Future<void> setDailyTime(int hour, int minute) => _set(() => _dailyTime = (hour, minute));

  Future<void> setSuggestTime(int hour, int minute) => _set(() => _suggestTime = (hour, minute));

  /// The clip a daily reminder opens: the one after the clip opened last time, reading the bab page by
  /// page so every clip gets its turn however long the bab grows; after the last one, the first again.
  /// If the last clip is gone (hidden or deleted), it goes on from the same position instead.
  /// Null when the bab has no clips.
  Future<DailyClip?> nextDailyClip(Future<BabClips> Function(String? cursor) loadPage) async {
    final clips = <Clip>[];
    final lastId = _dailyLastId;
    late Bab bab;
    String? cursor;
    var lastAt = -1;
    int? pick;
    do {
      final page = await loadPage(cursor);
      bab = page.bab;
      clips.addAll(page.items);
      cursor = page.nextCursor;
      if (lastId != null && lastAt < 0) lastAt = clips.indexWhere((c) => c.id == lastId);
      if (lastAt >= 0 && lastAt + 1 < clips.length) {
        pick = lastAt + 1;
      } else if (lastId == null && _dailyIndex < clips.length) {
        pick = _dailyIndex; // no clip remembered yet (or an older app version): by position
      }
    } while (pick == null && cursor != null);
    if (clips.isEmpty) return null;
    // After the last clip: the first again. The last clip gone: the clip now in its place (the ones after
    // it moved up by one). Nothing remembered: the saved position.
    pick ??= lastAt >= 0 ? 0 : (lastId != null ? max(0, _dailyIndex - 1) : _dailyIndex) % clips.length;
    _dailyLastId = clips[pick].id;
    _dailyIndex = pick + 1;
    await _store.write(_kDailyLastId, '$_dailyLastId');
    await _store.write(_kDailyIndex, '$_dailyIndex');
    return DailyClip(bab: bab, clips: clips, index: pick, nextCursor: cursor);
  }

  /// What would be scheduled now: one entry per notification. Pure, for tests and the settings screen.
  List<PlannedReminder> plan() {
    if (!_answered) return const [];
    return [
      if (_dailyOn && _config.daily.enabled)
        for (final day in _config.daily.days)
          PlannedReminder(dailyIdBase + day, ReminderPayload.daily, _config.daily, day, dailyTime),
      if (_suggestOn && _config.suggest.enabled)
        for (final day in _config.suggest.days)
          PlannedReminder(suggestIdBase + day, ReminderPayload.suggest, _config.suggest, day, suggestTime),
    ];
  }

  Future<void> _set(void Function() change, {bool askFirst = false}) async {
    if (askFirst && _permission != true) _permission = await _ask();
    if (!_answered) {
      // First choice made on the reminders screen instead of the card: only what they switch on.
      _answered = true;
      _dailyOn = false;
      _suggestOn = false;
    }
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
      await _notifier.cancel(allIds);
      for (final p in plan()) {
        await _notifier.scheduleWeekly(
          id: p.id,
          channel: p.payload,
          title: p.spec.title,
          body: p.spec.body,
          weekday: p.weekday,
          hour: p.time.$1,
          minute: p.time.$2,
          payload: p.payload,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }

  Future<void> _load() async {
    _answered = await _store.read(_kAnswered) == 'true';
    _dailyOn = await _store.read(_kDailyOn) != 'false';
    _suggestOn = await _store.read(_kSuggestOn) != 'false';
    _dailyTime = parseTime(await _store.read(_kDailyTime));
    _suggestTime = parseTime(await _store.read(_kSuggestTime));
    _dailyIndex = int.tryParse(await _store.read(_kDailyIndex) ?? '') ?? 0;
    _dailyLastId = int.tryParse(await _store.read(_kDailyLastId) ?? '');
    _fetchedAt = DateTime.tryParse(await _store.read(_kFetchedAt) ?? '');
    final cached = await _store.read(_kConfig);
    if (cached != null) {
      try {
        _config = ReminderConfig.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        // A cache from an older app version: ignore it, the server answers again soon.
      }
    }
  }

  Future<void> _save() async {
    await _store.write(_kAnswered, '$_answered');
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

/// One weekly notification: which reminder, on which day, at what time.
class PlannedReminder {
  const PlannedReminder(this.id, this.payload, this.spec, this.weekday, this.time);

  final int id;
  final String payload;
  final ReminderSpec spec;
  final int weekday;
  final (int, int) time;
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
