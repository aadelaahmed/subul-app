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
/// Rows go into abwab that already exist, or that the sheet's bab rows create (N24); missing sources are created by
/// name. Each row reports its own result, so a bad row never stops the others.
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

    // The sheet's abwab first: the new ones are created, and with the publish switch on, the ones that have clips
    // (in this paste, or already) are published; the others stay hidden so the home screen never lists an empty bab
    // (N28). An existing one also takes the sheet's description when it gives a different one.
    final babErrors = <ImportBab, String>{};
    for (final bab in sheet.babs.where((b) => b.ok)) {
      _results[bab.line] = null;
    }
    for (final bab in sheet.babs.where((b) => b.ok)) {
      if (!mounted) return;
      String result = '';
      try {
        final existing = bab.existing;
        if (existing == null) {
          bab.createdId = (await scope.admin.createBab(
                  slug: bab.slug, name: bab.name, description: bab.description, published: _publishes(sheet, bab)))
              .id;
        } else {
          final description = bab.description ?? existing.description;
          final publish = _publishes(sheet, bab) || existing.published;
          if (description != existing.description || publish != existing.published) {
            await scope.admin.updateBab(existing.id,
                slug: existing.slug,
                name: existing.name,
                description: description,
                sortOrder: existing.sortOrder,
                published: publish);
          }
        }
      } on ApiException catch (e) {
        result = errorMessage(e);
        babErrors[bab] = result;
      }
      if (mounted) setState(() => _results[bab.line] = result);
    }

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
      final babId = row.babId ?? row.newBab?.id;
      if (babId == null) {
        result = 'لم يُنشأ الباب «${row.newBab?.name ?? row.babText}»: ${babErrors[row.newBab] ?? ''}';
      } else if (sourceKey != null && sourceErrors.containsKey(sourceKey)) {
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
              babIds: [babId],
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

  /// With the switch on, a bab of the sheet is published only when it has clips: ready rows of this paste go into
  /// it, or it already has some.
  bool _publishes(ImportSheet sheet, ImportBab bab) =>
      _publish &&
      ((bab.existing?.clipCount ?? 0) > 0 ||
          sheet.rows.any((r) => r.ok && (identical(r.newBab, bab) || (r.babId != null && r.babId == bab.existing?.id))));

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
      body: LitBody(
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
          '(اختيارية). إن تُرك «من» فارغًا يُؤخذ الوقت من الرابط. صف فيه اسم الباب و«العنوان في الرابط» أو '
          '«وصف الباب» بلا رابط يُنشئ الباب إن لم يكن موجودًا.',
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
    final ready = sheet.readyCount, readyBabs = sheet.readyBabCount, skipped = sheet.problemCount;
    final total = ready + readyBabs;
    final added = _results.values.where((r) => r == '').length;
    final failed = _results.values.where((r) => r != null && r.isNotEmpty).length;
    // Bab rows and clip rows in the sheet's order.
    final items = <Object>[...sheet.babs, ...sheet.rows]
      ..sort((a, b) => _lineOf(a).compareTo(_lineOf(b)));
    // The summary and the publish switch scroll with the rows; only the buttons stay at the bottom.
    final header = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title,
        Text(
          switch (_stage) {
            _Stage.preview => '${_readyText(ready, readyBabs)}${skipped > 0 ? ' · $skipped فيه مشكلة ولن يُستورد' : ''}',
            _Stage.importing => 'جارٍ الاستيراد… $added من $total',
            _ => 'انتهى: أُضيف $added${failed > 0 ? ' · تعذّر $failed' : ''}${skipped > 0 ? ' · تُرك $skipped' : ''}',
          },
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        if (_stage == _Stage.preview) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(sheet.babs.isEmpty ? 'انشر المقاطع مباشرة' : 'انشر الأبواب والمقاطع مباشرة'),
            subtitle: Text(sheet.babs.isEmpty
                ? 'تظهر للمستخدمين في الأبواب المنشورة'
                : 'أبواب الجدول تُنشر، ومقاطعها تظهر للمستخدمين'),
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
          itemCount: items.length + 1,
          separatorBuilder: (context, index) => const SizedBox(height: 6),
          itemBuilder: (context, i) => i == 0
              ? header
              : switch (items[i - 1]) {
                  final ImportBab bab => _BabCard(
                      bab: bab,
                      result: _results[bab.line],
                      started: _stage != _Stage.preview,
                      publish: _publishes(sheet, bab),
                      waitsForClips: _publish && !_publishes(sheet, bab)),
                  final ImportRow row =>
                    _RowCard(row: row, result: _results[row.line], started: _stage != _Stage.preview),
                  _ => const SizedBox.shrink(),
                },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: switch (_stage) {
            _Stage.preview => ButtonRow(flex: const [1, 0], children: [
                FilledButton(
                  onPressed: total == 0 ? null : _import,
                  child: Text(total == 0 ? 'لا صفوف جاهزة' : 'استورد $total'),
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

int _lineOf(Object item) => switch (item) {
      final ImportBab b => b.line,
      final ImportRow r => r.line,
      _ => 0,
    };

/// "5 جاهز للاستيراد" as before; with bab rows "12 مقطع و3 باب جاهزة للاستيراد".
String _readyText(int clips, int babs) =>
    babs == 0 ? '$clips جاهز للاستيراد' : '$clips مقطع و$babs باب جاهزة للاستيراد';

/// A bab row of the sheet (N24): whether it is created or already there, and what the import does to it.
class _BabCard extends StatelessWidget {
  const _BabCard(
      {required this.bab, required this.result, required this.started, required this.publish, this.waitsForClips = false});

  final ImportBab bab;
  final String? result;
  final bool started;
  final bool publish;

  /// The switch is on but the bab has no clips yet: it stays hidden until it has some (N28).
  final bool waitsForClips;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final existing = bab.existing;
    final plan = [
      existing == null ? 'باب جديد (${bab.slug})' : 'باب موجود',
      if (publish && (existing == null || !existing.published)) 'يُنشر',
      if (waitsForClips && (existing == null || !existing.published)) 'مخفي حتى تُضاف مقاطعه',
      if (existing != null && bab.description != null && bab.description != existing.description) 'يُحدَّث وصفه',
    ].join(' · ');
    final (IconData icon, Color color, String? note) = switch ((bab.ok, started, result)) {
      (false, _, _) => (Icons.block, c.rejectedFg, bab.problems.join(' · ')),
      (true, false, _) => (Icons.folder_outlined, c.primary, null),
      (true, true, null) => (Icons.schedule, c.muted, null),
      (true, true, '') => (Icons.check_circle, c.primary, existing == null ? 'أُنشئ' : 'تم'),
      (true, true, final String reason) => (Icons.error_outline, c.rejectedFg, reason),
    };
    return Card(
      color: c.chip,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(bab.name.isEmpty ? '(باب بلا اسم)' : bab.name,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('سطر ${bab.line} · $plan'),
          if (note != null) Text(note, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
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
