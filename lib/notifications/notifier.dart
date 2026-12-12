/// What the reminders need from the phone's notification system. The real one is
/// `LocalNotifier` (flutter_local_notifications); tests use a fake that records calls.
abstract class Notifier {
  /// False where scheduled notifications don't exist (web, desktop, tests without a fake).
  bool get supported;

  /// Sets up channels and the time zone. [onTap] gets the payload of a notification the user taps
  /// while the app is running or in the background.
  Future<void> init({required void Function(String payload) onTap});

  /// The payload of the notification that started the app (it was not running), if any.
  Future<String?> launchPayload();

  /// Asks the user (Android 13+, iOS). True when notifications may be shown.
  Future<bool> requestPermission();

  /// Whether notifications may be shown right now, without asking: the user can switch them off (or
  /// back on) in the phone's settings at any time. Null where the phone cannot say.
  Future<bool?> notificationsEnabled();

  /// Shows [title]/[body] every week on [weekday] (1 = Monday) at [hour]:[minute], phone time; the first
  /// time on or after the day [from] (today when null).
  Future<void> scheduleWeekly({
    required int id,
    required String channel,
    required String title,
    required String body,
    required int weekday,
    required int hour,
    required int minute,
    required String payload,
    DateTime? from,
  });

  /// Shows [title]/[body] once, at [at] on the phone's clock (only the date, hour and minute count).
  /// A time already past shows nothing.
  Future<void> scheduleOnce({
    required int id,
    required String channel,
    required String title,
    required String body,
    required DateTime at,
    required String payload,
  });

  /// Shows [title]/[body] now (a broadcast that arrived while the app was open, NEXT-TASKS N18).
  Future<void> show({
    required int id,
    required String channel,
    required String title,
    required String body,
    required String payload,
  });

  Future<void> cancel(Iterable<int> ids);
}

/// For platforms without notifications: does nothing.
class NoNotifier implements Notifier {
  const NoNotifier();

  @override
  bool get supported => false;

  @override
  Future<void> init({required void Function(String payload) onTap}) async {}

  @override
  Future<String?> launchPayload() async => null;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool?> notificationsEnabled() async => null;

  @override
  Future<void> scheduleWeekly({
    required int id,
    required String channel,
    required String title,
    required String body,
    required int weekday,
    required int hour,
    required int minute,
    required String payload,
    DateTime? from,
  }) async {}

  @override
  Future<void> scheduleOnce({
    required int id,
    required String channel,
    required String title,
    required String body,
    required DateTime at,
    required String payload,
  }) async {}

  @override
  Future<void> show({
    required int id,
    required String channel,
    required String title,
    required String body,
    required String payload,
  }) async {}

  @override
  Future<void> cancel(Iterable<int> ids) async {}
}
