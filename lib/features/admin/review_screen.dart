import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_scope.dart';
import '../../app/length_bands.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';

/// Admin: suggestions grouped by video, soonest to expire first. Accept as a new clip (or onto a clip
/// that already exists for the video), or reject with an optional note.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  static const statuses = {'pending': 'قيد المراجعة', 'accepted': 'مقبولة', 'rejected': 'مرفوضة', 'expired': 'انتهت'};

  String _status = 'pending';
  Future<List<ReviewGroup>>? _queue;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue ??= AppScope.of(context).admin.reviewQueue(status: _status);
  }

  void _load([String? status]) {
    setState(() {
      _status = status ?? _status;
      _queue = AppScope.of(context).admin.reviewQueue(status: _status);
    });
  }

  Future<void> _accept(Submission s, List<ExistingClip> existing) async {
    final decision = await showDialog<_Acceptance>(
      context: context,
      builder: (_) => _AcceptDialog(submission: s, existing: existing),
    );
    if (decision == null || !mounted) return;
    final asNew = decision.existingClipId == null;
    await _run(() => AppScope.of(context).admin.accept(s.id,
        title: asNew ? decision.title : null,
        startSec: asNew ? decision.startSec : null,
        endSec: asNew ? decision.endSec : null,
        length: asNew ? decision.length : null,
        existingClipId: decision.existingClipId), 'قُبل الاقتراح');
  }

  Future<void> _reject(Submission s) async {
    final note = await showDialog<String>(context: context, builder: (_) => const _RejectDialog());
    if (note == null || !mounted) return;
    await _run(() => AppScope.of(context).admin.reject(s.id, note: note.isEmpty ? null : note), 'رُفض الاقتراح');
  }

  Future<void> _run(Future<Object?> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة الاقتراحات', style: TextStyle(fontWeight: FontWeight.w700))),
      body: Column(children: [
        // Grows with the font size (a fixed height clipped the chips at large text).
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            for (final e in statuses.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                // No wider than the screen: at the largest text a label wraps instead of running off it.
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 32),
                  child: ChoiceChip(
                    label: Text(e.value, maxLines: 2, softWrap: true),
                    selected: _status == e.key,
                    onSelected: (_) => _load(e.key),
                  ),
                ),
              ),
          ]),
        ),
        Expanded(
          child: FutureBuilder<List<ReviewGroup>>(
            future: _queue,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LoadingView();
              if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _load);
              final groups = snap.data!;
              if (groups.isEmpty) return const EmptyView(message: 'لا توجد اقتراحات هنا.', icon: Icons.task_alt);
              return RefreshIndicator(
                onRefresh: () async => _load(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: groups.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _GroupCard(
                    group: groups[i],
                    reviewable: _status == 'pending',
                    onAccept: _accept,
                    onReject: _reject,
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.reviewable, required this.onAccept, required this.onReject});

  final ReviewGroup group;
  final bool reviewable;
  final void Function(Submission, List<ExistingClip>) onAccept;
  final void Function(Submission) onReject;

  @override
  Widget build(BuildContext context) {
    final first = group.items.first;
    final expires = group.earliestExpiresAt;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(first.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              tooltip: 'افتح الفيديو',
              icon: const Icon(Icons.open_in_new, size: 20),
              onPressed: () => launchUrl(Uri.parse(first.url), mode: LaunchMode.externalApplication),
            ),
          ]),
          Text(
            [
              group.count == 1 ? 'اقتراح واحد' : '${group.count} اقتراحات',
              if (reviewable && expires != null) 'أقربها ينتهي ${daysLeftLabel(expires)}',
            ].join(' · '),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.colors.warning),
          ),
          for (final c in group.existingClips) ...[
            const SizedBox(height: 8),
            Pill(
                text: 'موجود بالفعل كمقطع: ${c.title}',
                background: context.colors.acceptedBg,
                foreground: context.colors.acceptedFg),
          ],
          for (final s in group.items) ...[
            const Divider(height: 22),
            // Who and where, then the times; the times move to their own line when the names are long.
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 2, children: [
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (s.length != null)
                  LengthTag(length: s.length!)
                else
                  Pill(
                      text: 'المدة غير معروفة',
                      background: context.colors.pendingBg,
                      foreground: context.colors.pendingFg),
                Text('${s.userName} · ${s.babName}', style: TextStyle(fontSize: 12, color: context.colors.muted)),
              ]),
              Text(
                s.startSec == null ? 'من البداية' : '${clock(s.startSec!)} →${s.endSec == null ? '' : ' ${clock(s.endSec!)}'}',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 12, color: context.colors.muted),
              ),
            ]),
            if (s.reason != null) ...[
              const SizedBox(height: 4),
              Text(s.reason!, style: const TextStyle(fontSize: 14, height: 1.6)),
            ],
            if (s.reviewNote != null) ...[
              const SizedBox(height: 4),
              Text('ملاحظة: ${s.reviewNote}', style: TextStyle(fontSize: 12, color: context.colors.muted)),
            ],
            if (reviewable) ...[
              const SizedBox(height: 10),
              ButtonRow(flex: const [2, 1], minWidth: 200, children: [
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  onPressed: () => onAccept(s, group.existingClips),
                  child: const Text('قبول'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  onPressed: () => onReject(s),
                  child: const Text('رفض'),
                ),
              ]),
            ],
          ],
        ]),
      ),
    );
  }
}

class _Acceptance {
  const _Acceptance({this.title, this.startSec, this.endSec, this.length, this.existingClipId});

  final String? title;

  /// Null: the times the user sent.
  final int? startSec;
  final int? endSec;

  /// The admin's own pick; null: computed by the server from the times.
  final ClipLength? length;
  final int? existingClipId;
}

class _AcceptDialog extends StatefulWidget {
  const _AcceptDialog({required this.submission, required this.existing});

  final Submission submission;
  final List<ExistingClip> existing;

  @override
  State<_AcceptDialog> createState() => _AcceptDialogState();
}

class _AcceptDialogState extends State<_AcceptDialog> {
  final _title = TextEditingController();
  late final _from = TextEditingController(text: _clockOrEmpty(widget.submission.startSec));
  late final _to = TextEditingController(text: _clockOrEmpty(widget.submission.endSec));
  int? _existingClipId;

  /// The admin tapped a length. Otherwise it is computed from the times, which the admin can set after
  /// watching the link (suggesting never asks YouTube how long a video is).
  ClipLength? _picked;

  static String _clockOrEmpty(int? sec) => sec == null ? '' : clock(sec);

  /// What the times give, the way the server will compute it; null when there is no end time.
  ClipLength? get _computed => lengthBands.value.classify(
        startSec: parseClock(_from.text) ?? 0,
        endSec: parseClock(_to.text),
        url: widget.submission.url,
      );

  bool get _timesValid {
    final from = _from.text.trim(), to = _to.text.trim();
    final start = parseClock(from), end = parseClock(to);
    if ((from.isNotEmpty && start == null) || (to.isNotEmpty && end == null)) return false;
    return end == null || end > (start ?? 0);
  }

  @override
  void dispose() {
    for (final c in [_title, _from, _to]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _timeField(TextEditingController c, String label, String hint) => TextField(
        controller: c,
        textDirection: TextDirection.ltr,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final asNew = _existingClipId == null;
    final computed = _computed;
    final length = _picked ?? computed;
    return AlertDialog(
      scrollable: true, // small phone + keyboard + large text: the title and field scroll, the buttons stay
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text('قبول الاقتراح'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.existing.isNotEmpty) ...[
          RadioGroup<int?>(
            groupValue: _existingClipId,
            onChanged: (v) => setState(() => _existingClipId = v),
            child: Column(children: [
              RadioListTile<int?>(value: null, title: const Text('مقطع جديد')),
              for (final c in widget.existing)
                RadioListTile<int?>(value: c.clipId, title: Text('أضِفه إلى: ${c.title}')),
            ]),
          ),
          const SizedBox(height: 8),
        ],
        if (asNew) ...[
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'عنوان المقطع'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          // Watch it to know where the part ends: the length is computed from these times.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(widget.submission.url), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('افتح الرابط'),
            ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _timeField(_from, 'من', '0:00')),
            const SizedBox(width: 10),
            Expanded(child: _timeField(_to, 'إلى', 'حتى النهاية')),
          ]),
          if (!_timesValid) ...[
            const SizedBox(height: 4),
            Text('اكتب الأوقات هكذا 41:05، والنهاية بعد البداية.',
                style: TextStyle(fontSize: 12, color: context.colors.error)),
          ],
          const SizedBox(height: 16),
          LengthChoice(
            value: length,
            onChanged: (v) => setState(() => _picked = v == computed ? null : v),
            helper: _picked != null
                ? 'اخترته بنفسك.'
                : computed != null
                    ? 'حُسب من الأوقات: ${computed.choice}. غيّره إن أردت.'
                    : 'لم نعرف المدة: أضف وقت النهاية بعد مشاهدة الرابط، أو اختر النوع.',
          ),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: asNew && (_title.text.trim().isEmpty || !_timesValid || length == null)
              ? null
              : () => Navigator.pop(
                  context,
                  _Acceptance(
                    title: _title.text.trim(),
                    startSec: parseClock(_from.text),
                    endSec: parseClock(_to.text),
                    length: _picked,
                    existingClipId: _existingClipId,
                  )),
          child: const Text('قبول'),
        ),
      ],
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true, // small phone + keyboard + large text: the title and note scroll, the buttons stay
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: const Text('رفض الاقتراح'),
        content: TextField(
          controller: _note,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'ملاحظة للمستخدم (اختيارية)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
            onPressed: () => Navigator.pop(context, _note.text.trim()),
            child: const Text('رفض'),
          ),
        ],
      );
}
