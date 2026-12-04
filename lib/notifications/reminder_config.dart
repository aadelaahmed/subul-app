/// What the server says about the two reminders (GET /api/v1/reminders): wording, days and time.
///
/// Days are 1 (Monday) to 7 (Sunday), like [DateTime.weekday]. The time is on the phone's own clock.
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

  /// The daily reminder opens the next clip of this bab.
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

class ReminderConfig {
  const ReminderConfig({required this.daily, required this.suggest});

  final ReminderSpec daily;
  final ReminderSpec suggest;

  bool get anyEnabled => daily.enabled || suggest.enabled;

  /// Used until the server has answered once (first start offline). Same wording as the server's
  /// defaults, so the first reminder never says something the server would not.
  static const fallback = ReminderConfig(
    daily: ReminderSpec(
      enabled: true,
      title: 'دقيقة لقلبك',
      body: 'مقطع اليوم من باب تزكية النفس في انتظارك',
      hour: 20,
      minute: 0,
      days: [1, 2, 3, 4, 5, 6, 7],
      babSlug: 'tazkiya',
    ),
    suggest: ReminderSpec(
      enabled: true,
      title: 'شاركنا مقطعًا نفعك',
      body: 'شفت مقطع عجبك؟ اقترحه علشان يوصل لغيرك',
      hour: 21,
      minute: 0,
      days: [2, 5],
    ),
  );

  factory ReminderConfig.fromJson(Map<String, dynamic> j) => ReminderConfig(
        daily: ReminderSpec.fromJson(j['daily'] as Map<String, dynamic>?),
        suggest: ReminderSpec.fromJson(j['suggest'] as Map<String, dynamic>?),
      );

  Map<String, dynamic> toJson() => {'daily': daily.toJson(), 'suggest': suggest.toJson()};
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
