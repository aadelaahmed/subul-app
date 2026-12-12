import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notifier.dart';

/// Scheduled notifications on Android and iOS through flutter_local_notifications.
///
/// Every reminder is a weekly notification (day of week + time), so it keeps repeating without the app
/// running. Android may deliver it a few minutes late ("inexact"): exact alarms need an extra permission
/// that a reminder does not justify.
class LocalNotifier implements Notifier {
  LocalNotifier([FlutterLocalNotificationsPlugin? plugin]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const _channels = {
    'daily': ('مقطع اليوم', 'تذكير يومي بمقطع: قصير، أو متوسط منتصف الأسبوع، أو طويل يوم الجمعة'),
    'suggest': ('اقتراح مقطع', 'تذكير باقتراح مقطع نفعك'),
    'broadcast': ('تنبيهات مهمة', 'رسائل من فريق سُبُل، مثل مقطع مهم'),
    'account': ('تنبيهات حسابي', 'حين يُقبل اقتراحك، وللمشرفين: اقتراح جديد ينتظر المراجعة'),
  };

  @override
  bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> init({required void Function(String payload) onTap}) async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Unknown zone name: most of our users are in Egypt.
      tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        // Permission is asked later, from the app's own opt-in card, not at first launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) onTap(payload);
      },
    );
    // The broadcasts' channel exists before the first one arrives: Firebase shows them on it (N18), loud enough to notice.
    // The same for personal notifications (N19).
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final channel in ['broadcast', 'account']) {
      final (name, description) = _channels[channel]!;
      await android?.createNotificationChannel(
          AndroidNotificationChannel(channel, name, description: description, importance: Importance.high));
    }
  }

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }

  @override
  Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? await android.areNotificationsEnabled() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, badge: false, sound: true) ?? false;
    }
    return false;
  }

  @override
  Future<bool?> notificationsEnabled() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return android.areNotificationsEnabled();
    return null; // iOS: with the first iOS build (audit P2-25 d)
  }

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
  }) async {
    final (name, description) = _channels[channel] ?? (channel, channel);
    final now = tz.TZDateTime.now(tz.local);
    final start = from == null ? null : tz.TZDateTime(tz.local, from.year, from.month, from.day);
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: nextWeekly(start != null && start.isAfter(now) ? start : now, weekday, hour, minute),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(channel, name, channelDescription: description),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      payload: payload,
    );
  }

  @override
  Future<void> scheduleOnce({
    required int id,
    required String channel,
    required String title,
    required String body,
    required DateTime at,
    required String payload,
  }) async {
    final when = tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour, at.minute);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    final (name, description) = _channels[channel] ?? (channel, channel);
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(channel, name, channelDescription: description),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> show({
    required int id,
    required String channel,
    required String title,
    required String body,
    required String payload,
  }) async {
    final (name, description) = _channels[channel] ?? (channel, channel);
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(channel, name,
            channelDescription: description, importance: Importance.high, priority: Priority.high),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }

  @override
  Future<void> cancel(Iterable<int> ids) async {
    for (final id in ids) {
      await _plugin.cancel(id: id);
    }
  }

  /// The first [weekday] at [hour]:[minute] after [now], built from the calendar date (not by adding
  /// 24-hour steps) so a daylight-saving change never shifts it by an hour.
  static tz.TZDateTime nextWeekly(tz.TZDateTime now, int weekday, int hour, int minute) {
    for (var i = 0; i <= 7; i++) {
      final t = tz.TZDateTime(now.location, now.year, now.month, now.day + i, hour, minute);
      if (t.weekday == weekday && t.isAfter(now)) return t;
    }
    return tz.TZDateTime(now.location, now.year, now.month, now.day + 7, hour, minute);
  }
}
