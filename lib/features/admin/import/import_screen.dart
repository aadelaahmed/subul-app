import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme.dart';
import '../../../common/format.dart';
import '../../../common/messages.dart';
import '../../../common/widgets.dart';
import '../../../core/api_exception.dart';
import '../../../models/models.dart';
import 'clip_import.dart';

/// Admin: add many clips at once. Copy rows from a sheet (or CSV), paste, check the preview, import.
/// Rows go into abwab that already exist; missing sources are created by name. Each row reports its
/// own result, so a bad row never stops the others.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

enum _Stage { paste, preview, importing, done }

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  _Stage _stage = _Stage.paste;
  ImportSheet? _sheet;
  bool _publish = true;

  /// «استخدم صورة الفيديو» for every imported clip.
  bool _useVideoPicture = true;

  /// Optional: the length for rows whose length the server can't compute (no end time, and a site that
  /// gives no length). Every other row's length is computed from its times.
  ClipLength? _length;
  bool _checking = false;
  String? _error;

  /// Result per row line: null = waiting, '' = added, otherwise the reason it failed.
  final Map<int, String?> _results = {};

  static const _example = 'الباب\tالرابط\tالرابط السمعي\tالعنوان\tمن\tإلى\tالملخص\tالمصدر\n'
      'باب الصبر\thttps://youtu.be/VIDEO_ID?t=2465\thttps://soundcloud.com/SHOW/EPISODE\tحين يطول البلاء\t\t48:15'
      '\tملخص قصير\tبودكاست وعي';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _preview() async {
    final sheet = parseImport(_text.text);
    if (sheet.error != null) {
      setState(() => _error = sheet.error);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final babs = await AppScope.of(context).admin.babs();
      resolveBabs(sheet, babs);
      if (!mounted) return;
      setState(() {
        _sheet = sheet;
        _stage = _Stage.preview;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _import() async {
    final sheet = _sheet!;
    final scope = AppScope.of(context);
    final ready = sheet.rows.where((r) => r.ok).toList();
    setState(() {
      _stage = _Stage.importing;
      _results
        ..clear()
        ..addEntries(ready.map((r) => MapEntry(r.line, null)));
    });

    // Sources by name; the ones the sheet names but the server lacks are created once each.
    final sourceIds = <String, int>{};
    final sourceErrors = <String, String>{};
    final wanted = ready.map((r) => r.sourceName).whereType<String>().toSet();
    if (wanted.isNotEmpty) {
      try {
        for (final s in await scope.api.sources()) {
          sourceIds[s.name.trim().toLowerCase()] = s.id;
        }
        for (final name in wanted) {
          final key = name.trim().toLowerCase();
          if (sourceIds.containsKey(key)) continue;
          try {
            sourceIds[key] = (await scope.admin.createSource(name: name.trim())).id;
          } on ApiException catch (e) {
            sourceErrors[key] = 'تعذّر إنشاء المصدر «$name»: ${errorMessage(e)}';
          }
        }
      } on ApiException catch (e) {
        for (final name in wanted) {
          sourceErrors[name.trim().toLowerCase()] = errorMessage(e);
        }
      }
    }

    for (final row in ready) {
      if (!mounted) return;
      final sourceKey = row.sourceName?.trim().toLowerCase();
      String result;
      if (sourceKey != null && sourceErrors.containsKey(sourceKey)) {
        result = sourceErrors[sourceKey]!;
      } else {
        Future<void> add(ClipLength? length) => scope.admin.createClip(
              url: row.link,
              audioUrl: row.audioLink,
              startSec: row.startSec,
              endSec: row.endSec,
              title: row.title,
              summary: row.summary,
              length: length,
              sourceId: sourceKey == null ? null : sourceIds[sourceKey],
              published: _publish,
              useVideoPicture: _useVideoPicture,
              babIds: [row.babId!],
            );
        try {
          try {
            await add(null); // computed by the server
          } on ApiException catch (e) {
            // Its length can't be computed: use the admin's pick for such rows, if they made one.
            if (_length == null || !e.fieldErrors.containsKey('length')) rethrow;
            await add(_length);
          }
          result = '';
        } on ApiException catch (e) {
          result = e.fieldErrors.containsKey('length') ? fieldMessage('length')! : errorMessage(e);
        }
      }
      if (mounted) setState(() => _results[row.line] = result);
    }
    if (mounted) setState(() => _stage = _Stage.done);
  }

  void _startOver({bool keepText = false}) => setState(() {
        if (!keepText) _text.clear();
        _sheet = null;
        _results.clear();
        _error = null;
        _stage = _Stage.paste;
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageBody(
        child: switch (_stage) {
          _Stage.paste => _pasteView(),
          _ => _rowsView(),
        },
      ),
    );
  }

  static const _title = PageHeader(title: 'استيراد مقاطع', back: true, padding: EdgeInsets.fromLTRB(0, 12, 0, 8));

  Widget _pasteView() => ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
        _title,
        const Text('انسخ الصفوف من Google Sheets أو Excel والصقها هنا، ومعها صف أسماء الأعمدة.',
            style: TextStyle(fontSize: 15, height: 1.6)),
        const SizedBox(height: 6),
        Text(
          'الأعمدة: الباب، العنوان، والرابط (فيديو) أو الرابط السمعي أو كلاهما (مطلوبة)، ثم من، إلى، الملخص، المصدر '
          '(اختيارية). الباب يجب أن يكون موجودًا. إن تُرك «من» فارغًا يُؤخذ الوقت من الرابط.',
          style: TextStyle(fontSize: 13, color: context.colors.muted, height: 1.6),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 8,
          maxLines: 16,
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontSize: 13, height: 1.5),
          decoration: InputDecoration(
            labelText: 'الصفوف',
            alignLabelWithHint: true,
            hintText: _example,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 12),
        ButtonRow(flex: const [1, 0], children: [
          FilledButton(
            onPressed: _checking ? null : _preview,
            child: _checking
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Text('معاينة'),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => setState(() => _text.text = _example),
            child: const Text('ضع مثالًا'),
          ),
        ]),
      ]);

  Widget _rowsView() {
    final sheet = _sheet!;
    final ready = sheet.readyCount, skipped = sheet.rows.length - ready;
    final added = _results.values.where((r) => r == '').length;
    final failed = _results.values.where((r) => r != null && r.isNotEmpty).length;
    // The summary and the publish switch scroll with the rows; only the buttons stay at the bottom.
    final header = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title,
        Text(
          switch (_stage) {
            _Stage.preview => '$ready جاهز للاستيراد${skipped > 0 ? ' · $skipped فيه مشكلة ولن يُستورد' : ''}',
            _Stage.importing => 'جارٍ الاستيراد… $added من $ready',
            _ => 'انتهى: أُضيف $added${failed > 0 ? ' · تعذّر $failed' : ''}${skipped > 0 ? ' · تُرك $skipped' : ''}',
          },
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (_stage == _Stage.preview) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('انشر المقاطع مباشرة'),
            subtitle: const Text('تظهر للمستخدمين في الأبواب المنشورة'),
            value: _publish,
            onChanged: (v) => setState(() => _publish = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(PictureChoice.label),
            subtitle: Text(_useVideoPicture
                ? 'لكل المقاطع: صورة الرابط إن وُجدت، وإلا صورة سُبُل.'
                : 'تظهر صورة سُبُل لكل المقاطع.'),
            value: _useVideoPicture,
            onChanged: (v) => setState(() => _useVideoPicture = v),
          ),
        ],
        if (_stage == _Stage.preview) ...[
          const SizedBox(height: 4),
          LengthChoice(
            label: 'نوع المقاطع التي لا نعرف مدتها (اختياري)',
            value: _length,
            onChanged: (v) => setState(() => _length = _length == v ? null : v), // tap again to clear
            helper: 'نوع كل مقطع يُحسب من أوقاته ومدة الفيديو. هذا الاختيار للمقاطع بلا وقت نهاية من مواقع لا تذكر المدة فقط.',
          ),
          const SizedBox(height: 8),
        ],
      ]),
    );
    return Column(children: [
      if (_stage == _Stage.importing) const LinearProgressIndicator(),
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          itemCount: sheet.rows.length + 1,
          separatorBuilder: (context, index) => const SizedBox(height: 6),
          itemBuilder: (context, i) => i == 0
              ? header
              : _RowCard(row: sheet.rows[i - 1], result: _results[sheet.rows[i - 1].line],
                  started: _stage != _Stage.preview),
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: switch (_stage) {
            _Stage.preview => ButtonRow(flex: const [1, 0], children: [
                FilledButton(
                  onPressed: ready == 0 ? null : _import,
                  child: Text(ready == 0 ? 'لا صفوف جاهزة' : 'استورد $ready'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => _startOver(keepText: true),
                  child: const Text('عدّل الصفوف'),
                ),
              ]),
            _Stage.done => ButtonRow(flex: const [1, 0], children: [
                FilledButton(onPressed: () => Navigator.pop(context, added), child: const Text('تم')),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _startOver,
                  child: const Text('استيراد آخر'),
                ),
              ]),
            _ => const SizedBox.shrink(),
          },
        ),
      ),
    ]);
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.row, required this.result, required this.started});

  final ImportRow row;
  final String? result;
  final bool started;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (IconData icon, Color color, String? note) = switch ((row.ok, started, result)) {
      (false, _, _) => (Icons.block, c.rejectedFg, row.problems.join(' · ')),
      (true, false, _) => (Icons.check_circle_outline, c.primary, null),
      (true, true, null) => (Icons.schedule, c.muted, null),
      (true, true, '') => (Icons.check_circle, c.primary, 'أُضيف'),
      (true, true, final String reason) => (Icons.error_outline, c.rejectedFg, reason),
    };
    final times = [
      if (row.startSec != null) 'من ${clock(row.startSec!)}',
      if (row.endSec != null) 'إلى ${clock(row.endSec!)}',
      if (row.sourceName != null) row.sourceName!,
    ].join(' · ');
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(row.title.isEmpty ? '(بلا عنوان)' : row.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('سطر ${row.line} · ${row.babText}${times.isEmpty ? '' : ' · $times'}'),
          if (note != null) Text(note, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}
