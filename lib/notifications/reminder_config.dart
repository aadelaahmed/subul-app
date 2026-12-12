import '../models/models.dart';

/// What the server says about the two reminders (GET /api/v1/reminders): wording, days and time.
///
/// Days are 1 (Monday) to 7 (Sunday), like [DateTime.weekday]; the app shows the week from Saturday to
/// Friday. The time is on the phone's own clock.
class ReminderSpec {
  const ReminderSpec({
    required this.enabled,
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
    required this.days,
    this.babSlug,
  });

  /// False when the server switched this reminder off for everyone.
  final bool enabled;
  final String title;
  final String body;
  final int hour;
  final int minute;
  final List<int> days;

  /// The daily reminder opens the next clip of this bab; null: a different bab each day (N21).
  final String? babSlug;

  static const off = ReminderSpec(enabled: false, title: '', body: '', hour: 20, minute: 0, days: []);

  bool get everyDay => days.length == 7;

  factory ReminderSpec.fromJson(Map<String, dynamic>? j) {
    if (j == null) return off;
    final (hour, minute) = parseTime(j['time']) ?? (20, 0);
    final days = (j['days'] is List ? j['days'] as List : const [])
        .whereType<num>()
        .map((d) => d.toInt())
        .where((d) => d >= 1 && d <= 7)
        .toSet()
        .toList()
      ..sort();
    final title = (j['title'] as String?)?.trim() ?? '';
    final body = (j['body'] as String?)?.trim() ?? '';
    final slug = (j['babSlug'] as String?)?.trim();
    return ReminderSpec(
      enabled: j['enabled'] == true && title.isNotEmpty && body.isNotEmpty && days.isNotEmpty,
      title: title,
      body: body,
      hour: hour,
      minute: minute,
      days: days,
      babSlug: slug == null || slug.isEmpty ? null : slug,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'title': title,
        'body': body,
        'time': formatTime(hour, minute),
        'days': days,
        'babSlug': babSlug,
      };
}

/// Which length of clip the daily reminder opens on each day: medium on [mediumDays] (mid-week), long
/// on [longDays] (Friday), short on the other days. Off (an older server): any clip of the bab.
class DailyLengths {
  const DailyLengths({
    required this.enabled,
    this.mediumDays = const [],
    this.longDays = const [],
    this.shortBody,
    this.mediumBody,
    this.longBody,
  });

  final bool enabled;
  final List<int> mediumDays;
  final List<int> longDays;

  /// Each kind's notification text; null uses the daily reminder's body.
  final String? shortBody;
  final String? mediumBody;
  final String? longBody;

  static const off = DailyLengths(enabled: false);

  /// The kind of clip for [weekday]; null when the plan is off (any clip).
  ClipLength? kindOn(int weekday) {
    if (!enabled) return null;
    if (longDays.contains(weekday)) return ClipLength.long;
    if (mediumDays.contains(weekday)) return ClipLength.medium;
    return ClipLength.short;
  }

  String? bodyFor(ClipLength? kind) => switch (kind) {
        ClipLength.short => shortBody,
        ClipLength.medium => mediumBody,
        ClipLength.long => longBody,
        null => null,
      };

  factory DailyLengths.fromJson(Map<String, dynamic>? j) {
    if (j == null) return off;
    List<int> days(Object? v) => (v is List ? v : const [])
        .whereType<num>()
        .map((d) => d.toInt())
        .where((d) => d >= 1 && d <= 7)
        .toSet()
        .toList()
      ..sort();
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final long = days(j['longDays']);
    return DailyLengths(
      enabled: j['enabled'] == true,
      mediumDays: days(j['mediumDays']).where((d) => !long.contains(d)).toList(), // long wins a clash
      longDays: long,
      shortBody: text(j['shortBody']),
      mediumBody: text(j['mediumBody']),
      longBody: text(j['longBody']),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'mediumDays': mediumDays,
        'longDays': longDays,
        'shortBody': shortBody,
        'mediumBody': mediumBody,
        'longBody': longBody,
      };
}

class ReminderConfig {
  const ReminderConfig({required this.daily, required this.suggest, this.dailyLengths = DailyLengths.off});

  final ReminderSpec daily;
  final ReminderSpec suggest;
  final DailyLengths dailyLengths;

  /// The daily reminder's kind of clip on [weekday] (null: any clip).
  ClipLength? dailyKindOn(int weekday) => dailyLengths.kindOn(weekday);

  /// Where the server's texts put the bab's name (NEXT-TASKS N21).
  static const babSlot = '{bab}';

  /// The daily text when the bab is not known yet (the weekly reminder after the planned days, or
  /// before the app has read the abwab once).
  static const generalDailyBody = 'مقطع اليوم في انتظارك';

  /// The daily notification's text on a day of this [kind], with [bab]'s name in its `{bab}`. A text
  /// that needs a name we don't have falls back to the daily body, then to [generalDailyBody].
  String dailyBody(ClipLength? kind, {String? bab}) {
    String? fill(String? text) {
      if (text == null || text.isEmpty) return null;
      if (!text.contains(babSlot)) return text;
      return bab == null ? null : text.replaceAll(babSlot, bab);
    }

    return fill(dailyLengths.bodyFor(kind)) ?? fill(daily.body) ?? generalDailyBody;
  }

  /// A different bab every day (no fixed bab from the server).
  bool get randomBab => daily.babSlug == null;

  bool get anyEnabled => daily.enabled || suggest.enabled;

  /// Used until the server has answered once (first start offline). Same wording as the server's
  /// defaults, so the first reminder never says something the server would not.
  static const fallback = ReminderConfig(
    daily: ReminderSpec(
      enabled: true,
      title: 'دقيقة لقلبك',
      body: 'مقطع اليوم من باب {bab} في انتظارك',
      hour: 20,
      minute: 0,
      days: [6, 7, 1, 2, 3, 4, 5],
    ),
    suggest: ReminderSpec(
      enabled: true,
      title: 'شاركنا مقطعًا نفعك',
      body: 'شفت مقطع عجبك؟ اقترحه علشان يوصل لغيرك',
      hour: 21,
      minute: 0,
      days: [2, 5],
    ),
    dailyLengths: DailyLengths(
      enabled: true,
      mediumDays: [2],
      longDays: [5],
      shortBody: 'مقطع قصير لليوم من باب {bab} في انتظارك',
      mediumBody: 'منتصف الأسبوع: مقطع متوسط من باب {bab} في انتظارك',
      longBody: 'يوم الجمعة: مقطع طويل من باب {bab} تختم به أسبوعك',
    ),
  );

  factory ReminderConfig.fromJson(Map<String, dynamic> j) => ReminderConfig(
        daily: ReminderSpec.fromJson(j['daily'] as Map<String, dynamic>?),
        suggest: ReminderSpec.fromJson(j['suggest'] as Map<String, dynamic>?),
        dailyLengths: DailyLengths.fromJson(j['dailyLengths'] as Map<String, dynamic>?),
      );

  Map<String, dynamic> toJson() =>
      {'daily': daily.toJson(), 'suggest': suggest.toJson(), 'dailyLengths': dailyLengths.toJson()};
}

/// "20:00" -> (20, 0). Null for anything that is not a valid HH:mm.
(int, int)? parseTime(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return (h, min);
}

String formatTime(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
