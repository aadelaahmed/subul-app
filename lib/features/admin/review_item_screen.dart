import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_scope.dart';
import '../../app/length_bands.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_field.dart';
import '../../common/link_icon.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import 'review_screen.dart';

/// One suggestion opened for review (doc 39): its picture and what the user sent, then the same form as adding a clip
/// (links, title filled from the link, times, length, abwab, picture switch), and «قبول» or «رفض» at the end. The
/// decision names the version it was taken on: when the user changed the suggestion meanwhile, the server refuses it,
/// the page loads the new version and says what changed, and the admin decides again.
class ReviewItemScreen extends StatefulWidget {
  const ReviewItemScreen({super.key, required this.submissionId});

  final int submissionId;

  static const changedMessage = 'عدّل المستخدم هذا الاقتراح بعد أن فتحته. راجع التغييرات ثم قرّر من جديد.';

  @override
  State<ReviewItemScreen> createState() => _ReviewItemScreenState();
}

class _ReviewItemScreenState extends State<ReviewItemScreen> {
  final _title = TextEditingController();
  final _url = TextEditingController();
  final _audioUrl = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  ReviewItem? _item;
  List<AdminBab> _babs = const [];
  Object? _loadError;
  bool _busy = false;

  /// What the user changed since the admin opened it (field name, before, after); empty when nothing did.
  List<(String, String, String)> _changes = const [];

  final Set<int> _babIds = {};
  int? _existingClipId;
  bool _useVideoPicture = true;
  ClipLength? _picked;

  /// The link's details, read when the page opens (and after «جلب»): its title fills the title, its picture shows.
  Video? _video;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [_title, _url, _audioUrl, _from, _to]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({Submission? before}) async {
    final admin = AppScope.of(context).admin;
    setState(() => _loadError = null);
    try {
      final item = await admin.reviewItem(widget.submissionId);
      final babs = await admin.babs();
      if (!mounted) return;
      final s = item.submission;
      setState(() {
        _item = item;
        _babs = babs;
        _changes = before == null ? const [] : _diff(before, s);
        _url.text = s.url ?? '';
        _audioUrl.text = s.audioUrl ?? '';
        _from.text = s.startSec == null ? '' : clock(s.startSec!);
        _to.text = s.endSec == null ? '' : clock(s.endSec!);
        _babIds
          ..clear()
          ..addAll([?s.babId]);
      });
      if (s.status == SubmissionStatus.pending) _resolve(quiet: true);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  static List<(String, String, String)> _diff(Submission a, Submission b) {
    String t(int? sec) => sec == null ? '—' : clock(sec);
    return [
      if (a.url != b.url) ('رابط الفيديو', a.url ?? '—', b.url ?? '—'),
      if (a.audioUrl != b.audioUrl) ('الرابط السمعي', a.audioUrl ?? '—', b.audioUrl ?? '—'),
      if (a.babId != b.babId) ('الباب', a.babName, b.babName),
      if (a.startSec != b.startSec) ('من', t(a.startSec), t(b.startSec)),
      if (a.endSec != b.endSec) ('إلى', t(a.endSec), t(b.endSec)),
      if (a.reason != b.reason) ('السبب', a.reason ?? '—', b.reason ?? '—'),
    ];
  }

  /// Reads the link's details: the title fills the title field when it is empty (the admin can change it), the
  /// picture and length show. [quiet]: on opening, a failure says nothing (the admin can still type a title).
  Future<void> _resolve({bool quiet = false}) async {
    final audio = _url.text.trim().isEmpty;
    final link = audio ? _audioUrl.text.trim() : _url.text.trim();
    if (link.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final resolved = await AppScope.of(
        context,
      ).admin.resolveVideo(link, kind: audio ? LinkKind.audio : LinkKind.video);
      if (!mounted) return;
      setState(() {
        _video = resolved.video;
        final title = resolved.video.title;
        if (_title.text.trim().isEmpty && title != null) _title.text = title;
      });
    } catch (e) {
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  String? get _linksError {
    final url = _url.text.trim(), audio = _audioUrl.text.trim();
    if (url.isEmpty && audio.isEmpty) return needOneLink;
    return (url.isEmpty ? null : wrongFieldMessage(url, LinkKind.video)) ??
        (audio.isEmpty ? null : wrongFieldMessage(audio, LinkKind.audio));
  }

  String get _linkToOpen => _url.text.trim().isNotEmpty ? _url.text.trim() : _audioUrl.text.trim();

  ClipLength? get _computed => lengthBands.value.classify(
    startSec: parseClock(_from.text) ?? 0,
    endSec: parseClock(_to.text),
    url: _linkToOpen,
    durationSec: _video?.durationSec,
  );

  bool get _timesValid {
    final from = _from.text.trim(), to = _to.text.trim();
    final start = parseClock(from), end = parseClock(to);
    if ((from.isNotEmpty && start == null) || (to.isNotEmpty && end == null)) return false;
    return end == null || end > (start ?? 0);
  }

  bool get _canAccept {
    final asNew = _existingClipId == null;
    return _linksError == null &&
        (!asNew ||
            (_title.text.trim().isNotEmpty && _timesValid && (_picked ?? _computed) != null && _babIds.isNotEmpty));
  }

  Future<void> _decide(Future<Object?> Function(int version) action, String done) async {
    final item = _item!;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action(item.submission.version);
      messenger.showSnackBar(SnackBar(content: Text(done)));
      navigator.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.fieldErrors.containsKey('version')) {
        // The user changed it meanwhile: show the new version and what changed, and let the admin decide again.
        await _load(before: item.submission);
        messenger.showSnackBar(const SnackBar(content: Text(ReviewItemScreen.changedMessage)));
      } else {
        messenger.showSnackBar(SnackBar(content: Text(unshownFieldError(e, const {}) ?? errorMessage(e))));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _accept() {
    final asNew = _existingClipId == null;
    _decide(
      (version) => AppScope.of(context).admin.accept(
        widget.submissionId,
        url: _url.text.trim(),
        audioUrl: _audioUrl.text.trim(),
        title: asNew ? _title.text.trim() : null,
        startSec: asNew ? parseClock(_from.text) : null,
        endSec: asNew ? parseClock(_to.text) : null,
        length: asNew ? _picked : null,
        babIds: _babIds.toList(),
        useVideoPicture: asNew ? _useVideoPicture : null,
        existingClipId: _existingClipId,
        version: version,
      ),
      'قُبل الاقتراح',
    );
  }

  Future<void> _reject() async {
    final note = await showDialog<String>(context: context, builder: (_) => const RejectDialog());
    if (note == null || !mounted) return;
    _decide(
      (version) =>
          AppScope.of(context).admin.reject(widget.submissionId, note: note.isEmpty ? null : note, version: version),
      'رُفض الاقتراح',
    );
  }

  Widget _linkField(TextEditingController c, LinkKind kind) => TextField(
    controller: c,
    keyboardType: TextInputType.url,
    textDirection: TextDirection.ltr,
    decoration: InputDecoration(
      labelText: linkLabel(kind),
      prefixIcon: ExcludeSemantics(child: LinkIcon(kind: kind, accent: true)),
    ),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final item = _item;
    const title = PageHeader(title: 'مراجعة الاقتراح', back: true, padding: EdgeInsets.fromLTRB(0, 12, 0, 8));
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 28);
    if (item == null) {
      return Scaffold(
        body: PageBody(
          child: ListView(
            padding: padding,
            children: [
              title,
              _loadError != null ? ErrorView(error: _loadError!, onRetry: _load) : const LoadingView(),
            ],
          ),
        ),
      );
    }
    final s = item.submission;
    final pending = s.status == SubmissionStatus.pending;
    final asNew = _existingClipId == null;
    final computed = _computed;
    final length = _picked ?? computed;
    final picture = item.picture ?? _video?.thumbnailUrl;
    return Scaffold(
      body: PageBody(
        child: ListView(
          padding: padding,
          children: [
            title,
            if (_changes.isNotEmpty) ...[_ChangesCard(changes: _changes), const SizedBox(height: 12)],
            // The picture, as the clip will show it.
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: LayoutBuilder(
                  builder: (context, size) {
                    final w = size.maxWidth;
                    return VideoThumb(url: picture, width: w, height: w * 9 / 16, radius: 16, arch: true);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            // What the user sent.
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.userName} · ${s.babName.isEmpty ? 'باب محذوف' : s.babName}',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colors.ink),
                    ),
                    Text(
                      'أُرسل ${sentLabel(s.createdAt)} · ${ReviewRowCard.times(s)}',
                      style: TextStyle(fontSize: 13.5, color: colors.muted),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Pill(
                          text: ReviewScreen.statuses[s.status.name] ?? s.status.name,
                          background: colors.chip,
                          foreground: colors.ink,
                        ),
                        if (s.length != null) LengthTag(length: s.length!),
                        if (item.sameLinkCount > 1)
                          Pill(
                            text: 'اقتُرح ${item.sameLinkCount} مرات',
                            background: colors.chip,
                            foreground: colors.ink,
                          ),
                        if (s.editedAt != null)
                          Pill(text: 'عدّله صاحبه', background: colors.pendingBg, foreground: colors.pendingFg),
                        if (pending)
                          Pill(
                            text: 'ينتهي ${daysLeftLabel(s.expiresAt)}',
                            background: colors.pendingBg,
                            foreground: colors.pendingFg,
                          ),
                      ],
                    ),
                    if (s.reason != null) ...[
                      const SizedBox(height: 8),
                      Text(s.reason!, style: TextStyle(fontSize: 16, height: 1.7, color: colors.body)),
                    ],
                    for (final (url, kind) in [(s.url, LinkKind.video), (s.audioUrl, LinkKind.audio)])
                      if (url != null)
                        LinkLine(
                          url: url,
                          kind: kind,
                          style: TextStyle(fontSize: 14, color: colors.ink),
                          trailing: IconButton(
                            tooltip: kind == LinkKind.video ? 'افتح الفيديو' : 'افتح الرابط السمعي',
                            icon: const Icon(Icons.open_in_new, size: 20),
                            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                          ),
                        ),
                    if (s.reviewNote != null) ...[
                      const SizedBox(height: 4),
                      Text('ملاحظة: ${s.reviewNote}', style: TextStyle(fontSize: 14, color: colors.muted)),
                    ],
                  ],
                ),
              ),
            ),
            if (pending) ...[
              const SizedBox(height: 16),
              if (item.existingClips.isNotEmpty) ...[
                RadioGroup<int?>(
                  groupValue: _existingClipId,
                  onChanged: (v) => setState(() => _existingClipId = v),
                  child: Column(
                    children: [
                      RadioListTile<int?>(value: null, contentPadding: EdgeInsets.zero, title: const Text('مقطع جديد')),
                      for (final c in item.existingClips)
                        RadioListTile<int?>(
                          value: c.clipId,
                          contentPadding: EdgeInsets.zero,
                          title: Text('أضِفه إلى: ${c.title}'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              _linkField(_url, LinkKind.video),
              const SizedBox(height: 10),
              _linkField(_audioUrl, LinkKind.audio),
              const SizedBox(height: 4),
              Text(
                _linksError ??
                    (asNew ? 'يمكنك إضافة الرابط الناقص أو تغييره.' : 'يُضاف إلى المقطع ما ينقصه من هذين الرابطين.'),
                style: TextStyle(fontSize: 12.5, color: _linksError == null ? colors.muted : colors.error),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _linkToOpen.isEmpty
                        ? null
                        : () => launchUrl(Uri.parse(_linkToOpen), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('افتح الرابط'),
                  ),
                  TextButton.icon(
                    onPressed: _linkToOpen.isEmpty || _busy ? null : () => _resolve(),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('جلب بيانات الرابط'),
                  ),
                ],
              ),
              if (asNew) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _title,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'عنوان المقطع'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _timeField(_from, 'من', '00:00')),
                    const SizedBox(width: 10),
                    Expanded(child: _timeField(_to, 'إلى (اختياري)', null)),
                  ],
                ),
                if (!_timesValid) ...[
                  const SizedBox(height: 4),
                  Text(
                    'اكتب الأوقات هكذا 41:05، والنهاية بعد البداية.',
                    style: TextStyle(fontSize: 12.5, color: colors.error),
                  ),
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
              const SizedBox(height: 16),
              const Text('الأبواب', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in _babs)
                    FilterChip(
                      label: Text(b.name),
                      selected: _babIds.contains(b.id),
                      onSelected: (on) => setState(() => on ? _babIds.add(b.id) : _babIds.remove(b.id)),
                    ),
                ],
              ),
              if (asNew) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(PictureChoice.label, style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    _useVideoPicture ? 'صورة الرابط إن وُجدت، وإلا صورة سُبُل.' : 'يرى المستخدمون صورة سُبُل.',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _useVideoPicture,
                  onChanged: (v) => setState(() => _useVideoPicture = v),
                ),
              ],
              const SizedBox(height: 16),
              ButtonRow(
                flex: const [2, 1],
                minWidth: 220,
                spacing: 12,
                children: [
                  FilledButton(
                    onPressed: _busy || !_canAccept ? null : _accept,
                    child: _busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                        : const Text('قبول'),
                  ),
                  OutlinedButton(onPressed: _busy ? null : _reject, child: const Text('رفض')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _timeField(TextEditingController c, String label, String? hint) => TextField(
    controller: c,
    textDirection: TextDirection.ltr,
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(labelText: label, hintText: hint),
    onChanged: (_) => setState(() {}),
  );
}

/// What the user changed after the admin opened the suggestion: each field, before and after.
class _ChangesCard extends StatelessWidget {
  const _ChangesCard({required this.changes});

  final List<(String, String, String)> changes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: colors.pendingBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.lamp, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ReviewItemScreen.changedMessage,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.pendingFg),
            ),
            for (final (field, before, after) in changes) ...[
              const SizedBox(height: 6),
              Text(
                field,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: colors.ink),
              ),
              Text('كان: $before', style: TextStyle(fontSize: 13.5, color: colors.muted)),
              Text('صار: $after', style: TextStyle(fontSize: 13.5, color: colors.ink)),
            ],
          ],
        ),
      ),
    );
  }
}

/// «رفض الاقتراح» with an optional note for the user.
class RejectDialog extends StatefulWidget {
  const RejectDialog({super.key});

  @override
  State<RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<RejectDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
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
