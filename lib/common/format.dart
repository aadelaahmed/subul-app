/// "41:05" or "1:02:03" for a number of seconds.
String clock(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// Reads "90", "1:30", "01:02:03" (also with Arabic-Indic digits) as seconds; null if it is not a time.
int? parseClock(String input) {
  final text = _westernDigits(input.trim());
  if (text.isEmpty) return null;
  final parts = text.split(':');
  if (parts.length > 3 || parts.any((p) => !RegExp(r'^\d+$').hasMatch(p))) return null;
  final nums = parts.map(int.parse).toList();
  if (nums.length > 1 && nums.skip(1).any((n) => n > 59)) return null;
  return nums.fold<int>(0, (total, n) => total * 60 + n);
}

/// "7 دقائق" style length, rounded up to whole minutes.
String minutesLabel(int seconds) {
  final m = (seconds / 60).ceil();
  if (m <= 1) return 'دقيقة';
  if (m == 2) return 'دقيقتان';
  if (m <= 10) return '$m دقائق';
  return '$m دقيقة';
}

/// "12 مقطعًا" / "3 مقاطع" / "مقطع واحد".
String clipsLabel(int n) {
  if (n == 0) return 'لا مقاطع بعد';
  if (n == 1) return 'مقطع واحد';
  if (n == 2) return 'مقطعان';
  if (n <= 10) return '$n مقاطع';
  return '$n مقطعًا';
}

/// "بعد 6 أيام" / "اليوم" until [when].
String daysLeftLabel(DateTime when, {DateTime? now}) {
  final days = when.difference(now ?? DateTime.now()).inHours ~/ 24;
  if (days <= 0) return 'اليوم';
  if (days == 1) return 'بعد يوم';
  if (days == 2) return 'بعد يومين';
  if (days <= 10) return 'بعد $days أيام';
  return 'بعد $days يومًا';
}

String _westernDigits(String s) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final ch in s.split('')) {
    final i = arabicIndic.indexOf(ch);
    buffer.write(i >= 0 ? '$i' : ch);
  }
  return buffer.toString();
}

/// The start time written in a video link, as the server reads it: `t=90`, `t=90s`, `t=1h2m3s`,
/// `start=90` or `#t=90`. Null when there is none (or the text is not a link). Only for showing the
/// user what will happen; the server decides.
int? startFromLink(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null || !uri.hasScheme) return null;
  String? value;
  try {
    value = uri.queryParameters['t'] ?? uri.queryParameters['start'];
  } on FormatException {
    return null; // broken %-escapes: the server will say what is wrong
  }
  if (value == null && uri.fragment.startsWith('t=')) value = uri.fragment.substring(2);
  if (value == null) return null;
  if (value.contains(':')) {
    // t=1:30 or t=1:02:03, as people type times (the server reads these too).
    final t = parseClock(value);
    return t != null && t > 0 ? t : null;
  }
  final m = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$').firstMatch(value.trim().toLowerCase());
  if (m == null) return null;
  final total = int.parse(m.group(1) ?? '0') * 3600 + int.parse(m.group(2) ?? '0') * 60 + int.parse(m.group(3) ?? '0');
  return total > 0 ? total : null;
}
