import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/length_bands.dart';
import '../../app/theme.dart';
import '../../common/form_scroll.dart';
import '../../common/format.dart';
import '../../common/link_field.dart';
import '../../common/playlists.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/picture_picker.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';

/// Admin: add a clip, or edit one. A clip is part of a video or audio recording (start, optional end) with its own
/// title, shown in one or more abwab. It has a video link (to watch), an audio link (to listen to), or both; the
/// editor can add, change or remove either while keeping one.
class ClipEditorScreen extends StatefulWidget {
  const ClipEditorScreen({super.key, this.clipId, this.babId});

  /// Null to add a new clip.
  final int? clipId;

  /// The bab the admin came from: preselected for a new clip.
  final int? babId;

  @override
  State<ClipEditorScreen> createState() => _ClipEditorScreenState();
}

class _ClipEditorScreenState extends State<ClipEditorScreen> {
  final _form = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _audioUrl = TextEditingController();
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  bool get _isNew => widget.clipId == null;

  List<AdminBab>? _babs;
  List<Source> _sources = const [];
  final Set<int> _babIds = {};
  int? _sourceId;
  bool _published = true;

  /// «استخدم صورة الفيديو»: on for new clips (the link's picture); off shows Subul's own.
  bool _useVideoPicture = true;

  /// «صورة من عندك» (doc 38): the clip's own picture as saved (a path on the server), one picked and not sent yet,
  /// and whether the admin took the saved one away. Sent after the clip itself is saved.
  String? _ownPicture;
  PickedPicture? _newPicture;
  bool _dropOwnPicture = false;

  /// Short, medium or long: the clip's current one, or the admin's pick. Computed by the server otherwise.
  ClipLength? _length;

  /// The admin tapped a length: sent as their pick. Otherwise the server computes it from the times.
  bool _lengthPicked = false;
  final _lengthKey = GlobalKey();
  ResolvedVideo? _resolved;
  VideoInfo? _video; // the edited clip's video
  bool _busy = false;
  Object? _loadError;

  /// Fields the server rejected on the last save, shown under each input.
  Map<String, String> _serverErrors = {};

  /// The fields this form marks itself when the server rejects them.
  static const _formFields = {'url', 'audioUrl', 'title', 'summary', 'startSec', 'endSec', 'length'};

  String? _serverError(String field) => _serverErrors.containsKey(field) ? fieldMessage(field) : null;

  @override
  void initState() {
    super.initState();
    if (widget.babId != null) _babIds.add(widget.babId!);
    // The length line under the choice says what the times will give.
    for (final c in [_url, _audioUrl, _from, _to]) {
      c.addListener(_timesChanged);
    }
    _url.addListener(_linkChanged);
    _audioUrl.addListener(_linkChanged);
    for (final c in [_url, _audioUrl]) {
      c.addListener(() {
        if (mounted && _playlist != _wasPlaylist) setState(() => _wasPlaylist = _playlist);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// The main link is a whole playlist (N17): no times and no length to choose.
  bool get _playlist => mainIsPlaylist(_url.text, _audioUrl.text);
  bool _wasPlaylist = false;

  void _timesChanged() {
    if (mounted && _isNew && !_lengthPicked) setState(() {});
  }

  @override
  void dispose() {
    _autoResolve?.cancel();
    for (final c in [_url, _audioUrl, _title, _summary, _from, _to]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final scope = AppScope.of(context);
    setState(() => _loadError = null);
    try {
      final babs = await scope.admin.babs();
      final sources = _isNew ? await scope.api.sources() : const <Source>[];
      AdminClip? clip;
      if (!_isNew) clip = await scope.admin.clip(widget.clipId!);
      if (!mounted) return;
      setState(() {
        _babs = babs;
        _sources = sources;
        if (clip != null) {
          _video = clip.clip.video;
          _url.text = clip.clip.videoLink?.url ?? '';
          _audioUrl.text = clip.clip.audioLink?.url ?? '';
          _title.text = clip.clip.title;
          _summary.text = clip.clip.summary ?? '';
          _from.text = clock(clip.clip.startSec);
          _to.text = clip.clip.endSec == null ? '' : clock(clip.clip.endSec!);
          _published = clip.published;
          _useVideoPicture = clip.clip.useVideoPicture;
          _ownPicture = clip.clip.ownPicture;
          _length = clip.clip.length;
          _babIds
            ..clear()
            ..addAll(clip.babIds);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Looks the link up (the video link, else the audio link): finds or creates its row and reads its title, picture
  /// and length (YouTube; SoundCloud and Spotify artwork). The form fills itself from it (doc 39): the title when it is
  /// empty, the start written in the link; the admin changes what they like before saving. [quiet]: when it runs by
  /// itself after a link is pasted, a failure says nothing (the admin can still type everything).
  Future<void> _resolve({bool quiet = false}) async {
    final audio = _url.text.trim().isEmpty;
    final url = audio ? _audioUrl.text.trim() : _url.text.trim();
    if (url.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final resolved = await AppScope.of(context)
          .admin
          .resolveVideo(url, sourceId: _sourceId, kind: audio ? LinkKind.audio : LinkKind.video);
      if (!mounted) return;
      setState(() {
        _resolved = resolved;
        if (_from.text.trim().isEmpty && resolved.startSecInLink != null) _from.text = clock(resolved.startSecInLink!);
        final title = resolved.video.title;
        if (_title.text.trim().isEmpty && title != null) _title.text = title;
      });
    } catch (e) {
      if (!quiet) messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A new clip's link pasted or typed: its details are read by themselves a moment later (doc 39).
  Timer? _autoResolve;
  String _resolvedLink = '';

  void _linkChanged() {
    if (!_isNew) return;
    final link = (_url.text.trim().isNotEmpty ? _url.text : _audioUrl.text).trim();
    if (link == _resolvedLink || Uri.tryParse(link)?.hasAuthority != true) return;
    _autoResolve?.cancel();
    _autoResolve = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || _busy) return;
      _resolvedLink = link;
      _resolve(quiet: true);
    });
  }

  Future<void> _pickPicture() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await PicturePicker.pick();
      if (picked == null || !mounted) return;
      setState(() {
        _newPicture = picked;
        _dropOwnPicture = false;
      });
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر فتح الصور: ${errorMessage(e)}')));
    }
  }

  void _removePicture() => setState(() {
        _newPicture = null;
        _dropOwnPicture = _ownPicture != null;
      });

  /// After the clip is saved: sends the picked picture, or takes the old one away. The clip stays saved when this
  /// fails; the message then says so.
  Future<Object?> _savePicture(int clipId) async {
    try {
      final admin = AppScope.of(context).admin;
      if (_newPicture != null) {
        await admin.setClipPicture(clipId, _newPicture!.bytes, _newPicture!.contentType);
      } else if (_dropOwnPicture) {
        await admin.removeClipPicture(clipId);
      }
      return null;
    } catch (e) {
      return e;
    }
  }

  Future<void> _save() async {
    setState(() => _serverErrors = {});
    final valid = _form.currentState?.validate() ?? false;
    if (!valid) {
      revealFirstError(_form, fallback: _lengthKey);
      return;
    }
    if (_babIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختر بابًا واحدًا على الأقل.')));
      return;
    }
    final admin = AppScope.of(context).admin;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final summary = _summary.text.trim();
    final start = _playlist ? null : parseClock(_from.text);
    final end = _playlist ? null : parseClock(_to.text);
    setState(() => _busy = true);
    try {
      final AdminClip saved;
      if (_isNew) {
        saved = await admin.createClip(
          url: _url.text.trim().isEmpty ? null : _url.text.trim(),
          audioUrl: _audioUrl.text.trim().isEmpty ? null : _audioUrl.text.trim(),
          sourceId: _sourceId,
          startSec: start,
          endSec: end,
          title: _title.text.trim(),
          summary: summary.isEmpty ? null : summary,
          length: _lengthPicked && !_playlist ? _length : null,
          published: _published,
          useVideoPicture: _useVideoPicture,
          babIds: _babIds.toList(),
        );
      } else {
        saved = await admin.updateClip(widget.clipId!,
            // As the admin left them: '' removes a link (the server keeps at least one).
            url: _url.text.trim(),
            audioUrl: _audioUrl.text.trim(),
            startSec: start ?? 0,
            endSec: end,
            title: _title.text.trim(),
            summary: summary.isEmpty ? null : summary,
            length: _lengthPicked ? _length : null,
            published: _published,
            useVideoPicture: _useVideoPicture,
            babIds: _babIds.toList());
      }
      final pictureError = await _savePicture(saved.clip.id);
      messenger.showSnackBar(SnackBar(
          content: Text(pictureError == null
              ? (_isNew ? 'أُضيف المقطع' : 'حُفظ المقطع')
              : '${_isNew ? 'أُضيف المقطع' : 'حُفظ المقطع'}، لكن لم تُحفظ الصورة: ${errorMessage(pictureError)}')));
      navigator.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.fieldErrors.isNotEmpty) {
        setState(() => _serverErrors = e.fieldErrors);
        _form.currentState?.validate();
        revealFirstError(_form, fallback: _lengthKey);
        // babIds and sourceId have no text input here: say it in a snackbar so it is not lost.
        final unshown = unshownFieldError(e, _formFields);
        if (unshown != null) messenger.showSnackBar(SnackBar(content: Text(unshown)));
      } else {
        messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المقطع؟'),
        content: const Text('يُحذف من كل الأبواب. إذا جاء من اقتراح مقبول فلن يُحذف؛ أخفِه بدلًا من ذلك.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: context.colors.danger, foregroundColor: Colors.white, minimumSize: const Size(88, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await AppScope.of(context).admin.deleteClip(widget.clipId!);
      messenger.showSnackBar(const SnackBar(content: Text('حُذف المقطع')));
      navigator.pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  String? _timeError(String? v, {bool isEnd = false}) {
    final text = v?.trim() ?? '';
    if (text.isEmpty) return null;
    final t = parseClock(text);
    if (t == null) return 'اكتب الوقت هكذا: 41:05';
    final start = parseClock(_from.text);
    if (isEnd && start != null && t <= start) return fieldMessage('endSec');
    final length = (_resolved?.video.durationSec) ?? _video?.durationSec;
    if (length != null && t > length) return 'الفيديو مدته ${clock(length)} فقط';
    return null;
  }

  /// What the server will do with the length: computed from the times unless the admin picks one.
  String _lengthHelper() {
    if (!_isNew) {
      return _lengthPicked
          ? 'اخترته بنفسك: يبقى كما هو حتى لو غيّرت الأوقات.'
          : 'يُحسب من الأوقات. إن غيّرت الأوقات يُحسب من جديد، إلا إذا اخترته بنفسك من قبل.';
    }
    if (_lengthPicked) return 'اخترته بنفسك.';
    final computed = lengthBands.value.classify(
      durationSec: _resolved?.video.durationSec ?? _video?.durationSec,
      startSec: parseClock(_from.text) ?? 0,
      endSec: parseClock(_to.text),
      url: _url.text.trim().isNotEmpty ? _url.text.trim() : _audioUrl.text.trim(),
    );
    return computed == null
        ? 'لم نعرف مدة الفيديو بعد: أضف وقت النهاية، أو اختر النوع بنفسك.'
        : 'يُحسب تلقائيًا: ${computed.choice}. اختر نوعًا آخر إن أردت.';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final babs = _babs;
    final videoTitle = _resolved?.video.title ?? _video?.title;
    final videoLength = _resolved?.video.durationSec ?? _video?.durationSec;
    final hasLink = _resolved != null || _video != null;
    final picture = _resolved?.video.thumbnailUrl ?? _video?.thumbnailUrl;
    final header = PageHeader(
      title: _isNew ? 'مقطع جديد' : 'تعديل المقطع',
      back: true,
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
      actions: [
        if (!_isNew)
          IconButton(
            tooltip: 'حذف المقطع',
            style: squareIconButton(context).copyWith(foregroundColor: WidgetStatePropertyAll(colors.error)),
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
      ],
    );
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 32);
    return Scaffold(
      body: LitBody(
        child: _loadError != null
          ? ListView(padding: padding, children: [header, ErrorView(error: _loadError!, onRetry: _load)])
          : babs == null
              ? ListView(padding: padding, children: [header, const LoadingView()])
              : Form(
                  key: _form,
                  child: FormScroll(padding: padding, children: [
                    header,
                    const SizedBox(height: 8),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: LinkField(
                          controller: _url,
                          kind: LinkKind.video,
                          validator: (v) {
                            final text = v?.trim() ?? '';
                            if (text.isEmpty) return _audioUrl.text.trim().isEmpty ? needOneLink : null;
                            return wrongFieldMessage(text, LinkKind.video) ?? _serverError('url');
                          },
                          onSubmitted: (_) => _resolve(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(72, 48)),
                          onPressed: _busy ? null : _resolve,
                          child: const Text('جلب'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    LinkField(
                      controller: _audioUrl,
                      kind: LinkKind.audio,
                      validator: (v) {
                        final text = v?.trim() ?? '';
                        if (text.isEmpty) return _serverError('audioUrl');
                        return wrongFieldMessage(text, LinkKind.audio) ?? _serverError('audioUrl');
                      },
                    ),
                    if (_isNew) ...[
                      if (_sources.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int?>(
                          initialValue: _sourceId,
                          isExpanded: true, // a long source name must not push the field off small screens
                          decoration: const InputDecoration(labelText: 'المصدر (اختياري)'),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('بدون مصدر')),
                            for (final s in _sources)
                              DropdownMenuItem<int?>(
                                  value: s.id, child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) => setState(() => _sourceId = v),
                        ),
                      ],
                    ],
                    if (hasLink) ...[
                      const SizedBox(height: 14),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (videoTitle != null || videoLength != null) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                child: Row(children: [
                                  Icon(Icons.smart_display_outlined, color: colors.ink),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(videoTitle ?? 'فيديو بدون عنوان من يوتيوب',
                                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colors.ink)),
                                      if (videoLength != null)
                                        Text('المدة ${clock(videoLength)}', style: TextStyle(color: colors.muted)),
                                    ]),
                                  ),
                                ]),
                              ),
                              Divider(height: 1, thickness: 1, color: colors.line),
                              const SizedBox(height: 4),
                            ],
                            PictureChoice(
                              picture: picture,
                              use: _useVideoPicture,
                              onChanged: (v) => setState(() => _useVideoPicture = v),
                            ),
                            Divider(height: 1, thickness: 1, color: colors.line),
                            const SizedBox(height: 12),
                            OwnPictureField(
                              saved: _dropOwnPicture ? null : _ownPicture,
                              picked: _newPicture?.bytes,
                              onPick: _busy ? null : _pickPicture,
                              onRemove: _busy ? null : _removePicture,
                            ),
                          ]),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _title,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'عنوان المقطع'),
                      validator: (v) => (v?.trim().isEmpty ?? true) ? fieldMessage('title') : _serverError('title'),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _summary,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: const InputDecoration(labelText: 'ملخص قصير (اختياري)', alignLabelWithHint: true),
                      validator: (_) => _serverError('summary'),
                    ),
                    const SizedBox(height: 6),
                    if (_playlist)
                      Text('قائمة تشغيل كاملة: لا أوقات لها، وتُعدّ طويلة.',
                          style: TextStyle(fontSize: 13.5, color: context.colors.muted))
                    else ...[
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: TextFormField(
                          controller: _from,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'من', hintText: '0:00'),
                          validator: (v) => _timeError(v) ?? _serverError('startSec'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _to,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'إلى (اختياري)', hintText: 'حتى النهاية'),
                          validator: (v) => _timeError(v, isEnd: true) ?? _serverError('endSec'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 16),
                    LengthChoice(
                      key: _lengthKey,
                      value: _lengthPicked || !_isNew ? _length : null,
                      onChanged: (v) => setState(() {
                        _length = v;
                        _lengthPicked = true;
                        _serverErrors = {..._serverErrors}..remove('length');
                      }),
                      helper: _lengthHelper(),
                      error: _serverError('length'),
                    ),
                    ],
                    const SizedBox(height: 16),
                    const Text('الأبواب', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final b in babs)
                        FilterChip(
                          label: Text(b.name),
                          selected: _babIds.contains(b.id),
                          onSelected: (on) => setState(() => on ? _babIds.add(b.id) : _babIds.remove(b.id)),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('منشور'),
                      subtitle: const Text('يظهر للمستخدمين في الأبواب المختارة'),
                      value: _published,
                      onChanged: (v) => setState(() => _published = v),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                          : Text(_isNew ? 'أضف المقطع' : 'حفظ'),
                    ),
                  ]),
                ),
      ),
    );
  }
}
