// Reading clips pasted from a spreadsheet, before anything is sent. Pure Dart, so it is tested directly.
//
// The admin copies rows from Google Sheets or Excel (cells arrive separated by tabs) or pastes CSV.
// The first row names the columns, in English or Arabic, in any order:
//   bab / الباب          required: an existing bab, by name or address (slug)
//   link / الرابط        the video link, e.g. YouTube (a time in it, t=, is used when "start" is empty)
//   audio / الرابط السمعي the audio link, e.g. SoundCloud; each row needs a video link, an audio link, or both
//   title / العنوان      required
//   start / من           optional: 41:05, 1:02:03 or seconds
//   end / إلى            optional
//   summary / الملخص     optional
//   source / المصدر      optional: a source by name; one that does not exist yet is created
//
// One sheet can also carry the abwab (NEXT-TASKS N24): a row with a bab's name and its address (slug) or description
// but no link and no title is a bab row. A bab the server lacks is created from it (it needs the address); with the
// publish switch on, the abwab of the sheet are published too. A row with only a bab name (the template's empty rows
// under each bab) is skipped.
//   slug / العنوان في الرابط   a bab row: the bab's address, e.g. tawba (lowercase letters, digits, dashes)
//   description / وصف الباب   a bab row: the line under its name (optional)
import '../../../common/format.dart';
import '../../../common/sites.dart';
import '../../../models/models.dart';

enum ImportField { bab, link, audio, title, start, end, summary, source, slug, description }

const Map<ImportField, List<String>> importHeaders = {
  ImportField.bab: ['bab', 'الباب', 'باب'],
  ImportField.link: ['link', 'url', 'الرابط', 'رابط'],
  ImportField.audio: ['audio', 'audiourl', 'الرابط السمعي', 'رابط سمعي', 'رابط صوتي', 'الصوت'],
  ImportField.title: ['title', 'العنوان', 'عنوان'],
  ImportField.start: ['start', 'from', 'من', 'البداية'],
  ImportField.end: ['end', 'to', 'إلى', 'الى', 'النهاية'],
  ImportField.summary: ['summary', 'الملخص', 'ملخص'],
  ImportField.source: ['source', 'المصدر', 'مصدر'],
  ImportField.slug: ['slug', 'address', 'العنوان في الرابط', 'عنوان الباب في الرابط'],
  ImportField.description: ['description', 'وصف الباب', 'الوصف', 'وصف'],
};

/// The address rule the server applies (AdminBabController.SLUG).
final babSlugPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// A bab row of the sheet (N24): one bab to create, or to publish (and describe) if it exists.
class ImportBab {
  ImportBab({required this.line, required this.name, required this.slug, this.description, List<String>? problems})
      : problems = problems ?? [];

  final int line;
  final String name;

  /// Empty when the sheet gives none (enough for a bab that exists).
  final String slug;
  final String? description;

  /// The bab it is, when it already exists (filled by [resolveBabs]); null: it is created.
  AdminBab? existing;

  /// Filled once created during the import.
  int? createdId;
  final List<String> problems;

  bool get ok => problems.isEmpty;
  bool get isNew => existing == null;
  int? get id => existing?.id ?? createdId;
}

/// One pasted row, checked. [problems] empty = ready to import.
class ImportRow {
  ImportRow({
    required this.line,
    required this.babText,
    this.link,
    this.audioLink,
    required this.title,
    this.startSec,
    this.endSec,
    this.summary,
    this.sourceName,
    this.babId,
    List<String>? problems,
  }) : problems = problems ?? [];

  /// 1-based line in the pasted text (the header is line 1).
  final int line;
  final String babText;
  /// The video link and the audio link; at least one (a row with neither has a problem).
  final String? link;
  final String? audioLink;
  final String title;
  final int? startSec;
  final int? endSec;
  final String? summary;
  final String? sourceName;

  /// Filled by [resolveBabs].
  int? babId;

  /// Its bab comes from a bab row of the sheet and is created during the import: its id is known only then.
  ImportBab? newBab;
  final List<String> problems;

  bool get ok => problems.isEmpty;
}

/// The whole paste: rows, or a reason nothing could be read.
class ImportSheet {
  ImportSheet(this.rows, {this.error, this.babs = const []});

  final List<ImportRow> rows;

  /// The bab rows, in sheet order (N24).
  final List<ImportBab> babs;

  /// Set when the paste itself cannot be read (no header, required column missing).
  final String? error;

  int get readyCount => rows.where((r) => r.ok).length;
  int get readyBabCount => babs.where((b) => b.ok).length;
  int get problemCount => rows.where((r) => !r.ok).length + babs.where((b) => !b.ok).length;
}

/// Reads the pasted text. Tabs win over commas when both appear (cells copied from a sheet).
ImportSheet parseImport(String text) {
  final lines = _splitLines(text);
  if (lines.isEmpty) return ImportSheet([], error: 'الصق الصفوف أولًا، وأولها صف أسماء الأعمدة.');
  final delimiter = lines.first.contains('\t') ? '\t' : ',';
  final header = _cells(lines.first, delimiter).map((h) => h.trim().toLowerCase()).toList();

  final columns = <ImportField, int>{};
  for (final entry in importHeaders.entries) {
    final i = header.indexWhere((h) => entry.value.contains(h));
    if (i >= 0) columns[entry.key] = i;
  }
  // A sheet of abwab only (an address or description column, no clip columns) needs no title or link column.
  final babsOnly = (columns.containsKey(ImportField.slug) || columns.containsKey(ImportField.description)) &&
      !columns.containsKey(ImportField.title) &&
      !columns.containsKey(ImportField.link) &&
      !columns.containsKey(ImportField.audio);
  final missing = [
    if (!columns.containsKey(ImportField.bab)) importHeaders[ImportField.bab]![1],
    if (!babsOnly && !columns.containsKey(ImportField.title)) importHeaders[ImportField.title]![1],
    // A link column: the video one, the audio one, or both.
    if (!babsOnly && !columns.containsKey(ImportField.link) && !columns.containsKey(ImportField.audio))
      'الرابط أو الرابط السمعي',
  ];
  if (missing.isNotEmpty) {
    return ImportSheet([], error: 'الصف الأول يجب أن يحوي أسماء الأعمدة. ناقص: ${missing.join('، ')}');
  }

  final rows = <ImportRow>[];
  final babs = <ImportBab>[];
  final babLines = <String, int>{};
  final seen = <String, int>{};
  for (var n = 1; n < lines.length; n++) {
    final cells = _cells(lines[n], delimiter);
    if (cells.every((c) => c.trim().isEmpty)) continue;
    String cell(ImportField f) {
      final i = columns[f];
      return i == null || i >= cells.length ? '' : cells[i].trim();
    }

    final problems = <String>[];
    final bab = cell(ImportField.bab), title = cell(ImportField.title);
    final link = cell(ImportField.link), audio = cell(ImportField.audio);
    final clipCells = [ImportField.link, ImportField.audio, ImportField.title, ImportField.start, ImportField.end,
        ImportField.summary, ImportField.source].map(cell);
    if (clipCells.every((c) => c.isEmpty)) {
      final slug = cell(ImportField.slug).toLowerCase(), description = cell(ImportField.description);
      // Only the bab's name: an empty row of the template, waiting for a clip.
      if (slug.isEmpty && description.isEmpty) continue;
      if (bab.isEmpty) problems.add('اسم الباب فارغ');
      if (bab.length > 120) problems.add('اسم الباب أطول من 120 حرفًا');
      if (slug.isNotEmpty && (slug.length > 60 || !babSlugPattern.hasMatch(slug))) {
        problems.add('العنوان في الرابط: حروف إنجليزية صغيرة وأرقام وشرطات، مثل tawba');
      }
      if (description.length > 500) problems.add('وصف الباب أطول من 500 حرف');
      final key = _norm(bab);
      if (bab.isNotEmpty && babLines.containsKey(key)) problems.add('الباب مكرر مع السطر ${babLines[key]}');
      babLines.putIfAbsent(key, () => n + 1);
      babs.add(ImportBab(
        line: n + 1,
        name: bab.trim().replaceAll(RegExp(r'\s+'), ' '),
        slug: slug,
        description: description.isEmpty ? null : description,
        problems: problems,
      ));
      continue;
    }
    if (bab.isEmpty) problems.add('الباب فارغ');
    if (link.isEmpty && audio.isEmpty) problems.add('لا رابط: ضع رابط الفيديو أو الرابط السمعي');
    for (final (text, kind, label) in [(link, LinkKind.video, 'الرابط'), (audio, LinkKind.audio, 'الرابط السمعي')]) {
      if (text.isEmpty) continue;
      if (!RegExp(r'^https?://\S+$').hasMatch(text)) {
        problems.add('$label لا يبدأ بـ https://');
      } else {
        // A SoundCloud link in the video column, or a YouTube link in the audio column.
        final wrong = wrongFieldMessage(text, kind);
        if (wrong != null) problems.add(wrong);
      }
    }
    if (title.isEmpty) problems.add('العنوان فارغ');
    if (title.length > 200) problems.add('العنوان أطول من 200 حرف');

    int? time(ImportField f, String label) {
      final raw = cell(f);
      if (raw.isEmpty) return null;
      final value = parseClock(raw);
      if (value == null) problems.add('وقت $label غير مفهوم: $raw');
      return value;
    }

    final start = time(ImportField.start, 'البداية') ??
        (cell(ImportField.start).isEmpty ? (startFromLink(link) ?? startFromLink(audio)) : null);
    final end = time(ImportField.end, 'النهاية');
    if (end != null && end <= (start ?? 0)) problems.add('النهاية يجب أن تكون بعد البداية');

    final key = '${bab.toLowerCase()}|$link|$audio|${start ?? 0}';
    if (seen.containsKey(key)) problems.add('مكرر مع السطر ${seen[key]}');
    seen.putIfAbsent(key, () => n + 1);

    final summary = cell(ImportField.summary), source = cell(ImportField.source);
    rows.add(ImportRow(
      line: n + 1,
      babText: bab,
      link: link.isEmpty ? null : link,
      audioLink: audio.isEmpty ? null : audio,
      title: title,
      startSec: start,
      endSec: end,
      summary: summary.isEmpty ? null : summary,
      sourceName: source.isEmpty ? null : source,
      problems: problems,
    ));
  }
  if (rows.isEmpty && babs.isEmpty) return ImportSheet([], error: 'لا صفوف تحت صف أسماء الأعمدة.');
  return ImportSheet(rows, babs: babs);
}

String _norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Matches each bab row and each clip row's bab to an existing bab, by name or address, ignoring case and extra
/// spaces. A bab row with no match is a new bab (it needs a free address); a clip row whose bab is a new bab of the
/// sheet goes into it once it is created.
void resolveBabs(ImportSheet sheet, List<AdminBab> babs) {
  final byKey = <String, AdminBab>{};
  final bySlug = {for (final b in babs) b.slug: b};
  for (final b in babs) {
    byKey[_norm(b.name)] = b;
    byKey[_norm(b.slug)] = b;
  }
  final sheetBabs = <String, ImportBab>{};
  for (final b in sheet.babs) {
    // By its name only: an address that is another bab's must not turn this row into that bab.
    final found = byKey[_norm(b.name)];
    if (found != null) {
      b.existing = found;
    } else if (b.slug.isEmpty) {
      b.problems.add('باب جديد: اكتب عنوانه في الرابط (حروف إنجليزية، مثل tawba)');
    } else if (bySlug[b.slug] case final other?) {
      b.problems.add('العنوان في الرابط «${b.slug}» لباب آخر: «${other.name}»');
    }
    sheetBabs.putIfAbsent(_norm(b.name), () => b);
    if (b.slug.isNotEmpty) sheetBabs.putIfAbsent(b.slug, () => b);
  }
  for (final row in sheet.rows) {
    if (row.babText.isEmpty) continue;
    final bab = byKey[_norm(row.babText)];
    final fromSheet = sheetBabs[_norm(row.babText)];
    if (bab != null) {
      row.babId = bab.id;
    } else if (fromSheet != null) {
      if (fromSheet.ok) {
        row.newBab = fromSheet;
      } else {
        row.problems.add('صف الباب «${fromSheet.name}» (سطر ${fromSheet.line}) فيه مشكلة');
      }
    } else {
      row.problems.add('لا يوجد باب باسم «${row.babText}»: أضف له صفًا في الجدول أو أنشئه من لوحة التحكم');
    }
  }
}

List<String> _splitLines(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n').where((l) => l.trim().isNotEmpty).toList();

/// One line into cells. Commas inside "double quotes" stay in the cell, "" is a quote (CSV rules).
List<String> _cells(String line, String delimiter) {
  if (delimiter == '\t') return line.split('\t');
  final cells = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quoted) {
      if (ch == '"' && i + 1 < line.length && line[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (ch == '"') {
        quoted = false;
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      quoted = true;
    } else if (ch == ',') {
      cells.add(cell.toString());
      cell.clear();
    } else {
      cell.write(ch);
    }
  }
  cells.add(cell.toString());
  return cells;
}
