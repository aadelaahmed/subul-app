import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/app_scope.dart';
import '../../app/length_bands.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_field.dart';
import '../../common/playlists.dart';
import '../../common/link_icon.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import 'clip_editor_screen.dart';
import 'review_screen.dart';
import 'same_video_clips.dart';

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

  /// «قبول» was tapped with something missing: each missing field says so in red (doc 41). Until then the form is quiet.
  bool _tried = false;

  /// The link was read but gave no title, or could not be read: the title field asks for one.
  bool _noTitleFromLink = false;

  /// A clip the admin found with «أضِفه إلى مقطع آخر» (doc 41): the same episode under another link.
  AdminSearchHit? _searched;

  /// Clips whose titles look like the link's, other than the ones sharing its links: «قد يكون هذا المقطع».
  List<AdminSearchHit> _similar = const [];

  final _linksKey = GlobalKey(), _titleKey = GlobalKey(), _timesKey = GlobalKey();
  final _lengthKey = GlobalKey(), _babsKey = GlobalKey();

  static const titleMissing = 'اكتب عنوان المقطع.';
  static const noTitleFromLink = 'لم نجد عنوانًا لهذا الرابط، اكتبه.';
  static const lengthMissing = 'اختر نوع المقطع.';
  static const babsMissing = 'اختر بابًا واحدًا على الأقل.';
  static const fixMarked = 'أكمل الحقول المعلّمة بالأحمر.';
  static const otherClipLabel = 'أضِفه إلى مقطع آخر…';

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
        // The user's title for the clip (N17) fills the field; on a reload after their edit, their new one does.
        if (s.title != null && (_title.text.trim().isEmpty || (before != null && before.title != s.title))) {
          _title.text = s.title!;
        }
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
      if (a.title != b.title) ('العنوان', a.title ?? '—', b.title ?? '—'),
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
      final title = resolved.video.title;
      setState(() {
        _video = resolved.video;
        if (_title.text.trim().isEmpty && title != null) _title.text = title;
        _noTitleFromLink = title == null;
      });
      if (title != null) _findSimilar(title);
    } catch (e) {
      if (mounted) setState(() => _noTitleFromLink = true);
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  /// «قد يكون هذا المقطع» (doc 41): clips titled like the link, other than those already listed. Only a hint: a
  /// failure shows nothing.
  Future<void> _findSimilar(String title) async {
    try {
      final hits = await AppScope.of(context).admin.similar(title);
      if (!mounted) return;
      final listed = {for (final c in _item?.existingClips ?? const <ExistingClip>[]) c.clipId};
      setState(() => _similar = [for (final h in hits) if (!listed.contains(h.clip.id)) h]);
    } catch (_) {}
  }

  /// Opens a clip to compare; back returns to this page as it was.
  void _openClip(int clipId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClipEditorScreen(clipId: clipId)));

  Future<void> _pickClip() async {
    final hit = await showDialog<AdminSearchHit>(
      context: context,
      builder: (_) => ClipPickerDialog(initialQuery: _title.text.trim()),
    );
    if (hit == null || !mounted) return;
    setState(() {
      _searched = hit;
      _existingClipId = hit.clip.id;
    });
  }

  /// «قبول» is always there (doc 41: on Adel's phone a disabled amber button looked gone). With something missing it
  /// marks every missing field, scrolls to the first and says so; otherwise it accepts.
  void _onAccept() {
    if (_canAccept) return _accept();
    final asNew = _existingClipId == null;
    setState(() => _tried = true);
    final first = [
      if (_linksError != null) _linksKey,
      if (asNew && _title.text.trim().isEmpty) _titleKey,
      if (asNew && !_timesValid) _timesKey,
      if (asNew && (_picked ?? _computed) == null) _lengthKey,
      if (asNew && _babIds.isEmpty) _babsKey,
    ].firstOrNull?.currentContext;
    if (first != null) {
      Scrollable.ensureVisible(first, duration: const Duration(milliseconds: 300), alignment: 0.15);
    }
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(fixMarked)));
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

  /// The main link is a whole playlist (N17): no times, and it is long.
  bool get _playlist => mainIsPlaylist(_url.text, _audioUrl.text);

  bool get _timesValid {
    if (_playlist) return true;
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

  /// «34:00 – 41:00 · الصبر، التوبة · مخفي» for a clip found by search or by its title.
  static String _hitLine(AdminSearchHit h) => [
    SameVideoClips.times(h.clip.startSec, h.clip.endSec),
    if (h.babs.isNotEmpty) h.babs.map((b) => b.name).join('، '),
    if (!h.published) 'مخفي',
  ].join(' · ');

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
    // The last buttons stay above the phone's home bar or button bar.
    final padding = EdgeInsets.fromLTRB(20, 0, 20, 28 + MediaQuery.paddingOf(context).bottom);
    if (item == null) {
      return Scaffold(
        body: LitBody(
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
      body: LitBody(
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
                    return VideoThumb(url: picture, width: w, height: w * 9 / 16, radius: 16);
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
                        if (s.isPlaylist) const PlaylistTag() else if (s.length != null) LengthTag(length: s.length!),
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
              RadioGroup<int?>(
                groupValue: _existingClipId,
                onChanged: (v) => setState(() => _existingClipId = v),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (item.existingClips.isNotEmpty)
                      SameVideoClips(
                        clips: item.existingClips,
                        suggestionStart: parseClock(_from.text) ?? s.startSec,
                        suggestionEnd: parseClock(_to.text) ?? s.endSec,
                        episodeSec: _video?.durationSec,
                        onOpen: _openClip,
                      )
                    else if (_similar.isNotEmpty || _searched != null)
                      RadioListTile<int?>(
                        value: null,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(SameVideoClips.newClipLabel),
                      ),
                    for (final h in _similar)
                      RadioListTile<int?>(
                        value: h.clip.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text('قد يكون هذا المقطع: ${h.clip.title}'),
                        subtitle: Text(_hitLine(h), style: TextStyle(color: colors.muted, height: 1.5)),
                        secondary: IconButton(
                          tooltip: SameVideoClips.openLabel,
                          icon: const Icon(Icons.open_in_new),
                          onPressed: () => _openClip(h.clip.id),
                        ),
                      ),
                    if (_searched case final h?)
                      if (!item.existingClips.any((c) => c.clipId == h.clip.id) && !_similar.any((x) => x.clip.id == h.clip.id))
                        RadioListTile<int?>(
                          value: h.clip.id,
                          contentPadding: EdgeInsets.zero,
                          title: Text('أضِفه إلى: ${h.clip.title}'),
                          subtitle: Text(_hitLine(h), style: TextStyle(color: colors.muted, height: 1.5)),
                          secondary: IconButton(
                            tooltip: SameVideoClips.openLabel,
                            icon: const Icon(Icons.open_in_new),
                            onPressed: () => _openClip(h.clip.id),
                          ),
                        ),
                  ],
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy ? null : _pickClip,
                  icon: const Icon(Icons.manage_search, size: 20),
                  label: const Text(otherClipLabel),
                ),
              ),
              const SizedBox(height: 8),
              KeyedSubtree(key: _linksKey, child: _linkField(_url, LinkKind.video)),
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
                  key: _titleKey,
                  controller: _title,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: 'عنوان المقطع',
                    errorText: _tried && _title.text.trim().isEmpty ? titleMissing : null,
                    helperText: _noTitleFromLink && _title.text.trim().isEmpty ? noTitleFromLink : null,
                    helperMaxLines: 3, // at large text on a small phone the line wraps
                    errorMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                if (_playlist)
                  Text('قائمة تشغيل كاملة: لا أوقات لها، وتُعدّ طويلة.',
                      style: TextStyle(fontSize: 13.5, color: colors.muted))
                else ...[
                Row(
                  key: _timesKey,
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
                  key: _lengthKey,
                  error: _tried && length == null ? lengthMissing : null,
                  value: length,
                  onChanged: (v) => setState(() => _picked = v == computed ? null : v),
                  helper: _picked != null
                      ? 'اخترته بنفسك.'
                      : computed != null
                      ? 'حُسب من الأوقات: ${computed.choice}. غيّره إن أردت.'
                      : 'لم نعرف المدة: أضف وقت النهاية بعد مشاهدة الرابط، أو اختر النوع.',
                ),
                ],
              ],
              const SizedBox(height: 16),
              const Text('الأبواب', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                key: _babsKey,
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
              if (_tried && asNew && _babIds.isEmpty) ...[
                const SizedBox(height: 6),
                Text(babsMissing, style: TextStyle(fontSize: 12.5, color: colors.error)),
              ],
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
                    onPressed: _busy ? null : _onAccept,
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
          border: Border.all(color: colors.accent, width: 1.5),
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
