import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/admin_api.dart';
import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../suggest/suggest_screen.dart';

/// One clip: what it is about, where it starts, and a button per link that opens it at that moment: the video link
/// (to watch, a play mark) and the audio link (to listen to, headphones).
class ClipScreen extends StatefulWidget {
  const ClipScreen({
    super.key,
    required this.bab,
    required this.clips,
    required this.index,
    this.total,
    this.loadMore,
    this.hidden,
    this.onVisibilityChanged,
    this.crumb,
  });

  final Bab bab;

  /// The bab's clips loaded so far, so "next" works without another call.
  final List<Clip> clips;
  final int index;

  /// How many clips the list has in all (e.g. only the short ones); null: the whole bab.
  final int? total;

  /// Fetches the bab's next page into [clips]; null when every clip is already loaded.
  final Future<void> Function()? loadMore;

  /// Ids of clips an admin hid while browsing, shared with the list behind this screen. Null: kept here.
  final Set<int>? hidden;

  /// Told after an admin showed or hid a clip from this screen.
  final void Function(int clipId, bool published)? onVisibilityChanged;

  /// What the top says instead of «bab · 2 من 8», for a clip opened outside its bab (an accepted suggestion whose clip
  /// is no longer in the bab it was suggested for).
  final String? crumb;

  @override
  State<ClipScreen> createState() => _ClipScreenState();
}

class _ClipScreenState extends State<ClipScreen> {
  bool _loadingNext = false;
  bool _savingVisibility = false;
  late final Set<int> _hidden = widget.hidden ?? <int>{};

  Bab get bab => widget.bab;
  List<Clip> get clips => widget.clips;
  int get index => widget.index;
  Clip get clip => clips[index];
  int get _total => widget.total ?? bab.clipCount;

  Future<void> _next() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (index + 1 >= clips.length && widget.loadMore != null) {
      setState(() => _loadingNext = true);
      try {
        await widget.loadMore!();
      } finally {
        if (mounted) setState(() => _loadingNext = false);
      }
    }
    if (!mounted) return;
    if (index + 1 < clips.length) {
      navigator.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => ClipScreen(
          bab: bab,
          clips: clips,
          index: index + 1,
          total: widget.total,
          loadMore: widget.loadMore,
          hidden: _hidden,
          onVisibilityChanged: widget.onVisibilityChanged,
        ),
      ));
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('هذا آخر مقطع في الباب.')));
    }
  }

  /// Opens one of the clip's links (the main one by default) in its app: YouTube, SoundCloud, Spotify...
  Future<void> _open(BuildContext context, [ClipLink? link]) async {
    final target = link ?? clip.ways.first;
    final ok = await launchUrl(Uri.parse(target.openUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(target.isAudio ? 'تعذّر فتح الرابط السمعي.' : 'تعذّر فتح الفيديو.')));
    }
  }

  /// Admin only: shows or hides this clip for users. Hiding can be undone from the snackbar.
  void _setPublished(bool published) {
    if (_savingVisibility) return;
    _applyPublished(AppScope.of(context).admin, ScaffoldMessenger.of(context), clip.id, published);
  }

  /// Works on what it was given, not on this screen, so "Undo" still works after "next" replaced it.
  Future<void> _applyPublished(AdminApi admin, ScaffoldMessengerState messenger, int id, bool published) async {
    if (mounted) setState(() => _savingVisibility = true);
    try {
      await admin.setClipPublished(id, published);
      published ? _hidden.remove(id) : _hidden.add(id);
      widget.onVisibilityChanged?.call(id, published);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(published
          ? const SnackBar(content: Text('المقطع ظاهر للمستخدمين الآن.'))
          : SnackBar(
              content: const Text('أُخفي المقطع عن المستخدمين.'),
              action: SnackBarAction(label: 'تراجع', onPressed: () => _applyPublished(admin, messenger, id, true)),
            ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _savingVisibility = false);
    }
  }

  /// A link button's text (the main link's by default): watch for a video link, listen for an audio link.
  /// Promises the start minute only when the link really opens there.
  static String watchLabel(Clip clip, [ClipLink? link]) {
    final l = link ?? clip.ways.first;
    if (clip.isPlaylist) return l.isAudio ? 'استمع إلى القائمة' : 'شاهد القائمة';
    if (l.isAudio) {
      if (clip.startSec == 0) return 'استمع إلى المقطع';
      return l.opensAtStart ? 'استمع من الدقيقة ${clock(clip.startSec)}' : 'استمع إلى التسجيل';
    }
    if (clip.startSec == 0) return 'شاهد المقطع';
    return l.opensAtStart ? 'شاهد من الدقيقة ${clock(clip.startSec)}' : 'شاهد الفيديو';
  }

  /// What a screen reader says for a link button: its text and the app it opens in.
  static String watchSemantics(Clip clip, ClipLink link) => isNamedSite(link.site)
      ? '${watchLabel(clip, link)}، في ${siteName(link.site)}'
      : watchLabel(clip, link);

  /// What the picture says to a screen reader: it opens the main link.
  String get _mainLabel {
    final main = clip.ways.first;
    final verb = main.isAudio ? 'استمع' : 'شاهد';
    if (isNamedSite(main.site)) return '$verb في ${siteName(main.site)}';
    return main.isAudio ? 'استمع إلى التسجيل' : 'شاهد الفيديو';
  }

  /// Whether every link lands on the clip's start.
  static bool _allAtStart(Clip clip) => clip.startSec == 0 || clip.ways.every((l) => l.opensAtStart);

  /// The line under the buttons: which app each link opens (the buttons only show watch or listen), where they open,
  /// and what to do when one can't jump to the start.
  static String openNote(Clip clip) {
    final ways = clip.ways;
    if (clip.isPlaylist) {
      final main = ways.first;
      return isNamedSite(main.site) ? 'يفتح القائمة كاملة في ${siteName(main.site)}' : 'يفتح القائمة كاملة';
    }
    final at = clock(clip.startSec);
    if (ways.length == 1) {
      final only = ways.single;
      if (_allAtStart(clip)) {
        final where = isNamedSite(only.site) ? 'في ${siteName(only.site)} ' : '';
        return 'يفتح $whereعند بداية الجزء المختار';
      }
      return '${only.isAudio ? 'يفتح التسجيل' : 'يفتح الفيديو'} من أوله. انتقل إلى الدقيقة $at لتبدأ المقطع.';
    }
    // Two links: «الفيديو على يوتيوب والصوت على ساوند كلاود», when both sites have a name.
    final apps = ways.every((l) => isNamedSite(l.site))
        ? ways.map((l) => '${l.isAudio ? 'الصوت' : 'الفيديو'} على ${siteName(l.site)}').join(' و')
        : null;
    if (_allAtStart(clip)) {
      return apps == null ? 'يفتح كلاهما عند بداية الجزء المختار' : '$apps، ويفتح كلاهما عند بداية الجزء المختار';
    }
    final first = apps == null ? '' : '$apps. ';
    final late = ways.where((l) => !l.opensAtStart).toList();
    if (late.length == ways.length) return '$firstيفتح الرابطان من أولهما. انتقل إلى الدقيقة $at لتبدأ المقطع.';
    return '$firstيفتح ${late.first.isAudio ? 'الرابط السمعي' : 'الفيديو'} من أوله: انتقل فيه إلى الدقيقة $at.';
  }

  @override
  Widget build(BuildContext context) {
    final length = clip.lengthSec;
    final hasNext = index + 1 < clips.length || widget.loadMore != null;
    final isAdmin = AppScope.of(context).session.isAdmin;
    final isHidden = _hidden.contains(clip.id);
    final colors = context.colors;
    final crumb = widget.crumb ?? '${bab.name} · ${index + 1} من ${_total > clips.length ? _total : clips.length}';
    final sourceName = clip.source?.name ?? clip.video.channelTitle;
    final episode = [
      ?clip.video.title,
      if (clip.video.durationSec != null) 'حلقة طولها ${clock(clip.video.durationSec!)}',
    ].join(' · ');
    const glass = Color(0xB80B1220);
    return Scaffold(
      // An iPhone on its side: nothing under the notch or the Dynamic Island at either side.
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(padding: EdgeInsets.zero, children: [
        // The picture across the top (Siraj): back and where you are in the bab over it, the lamp-lit play button in
        // the middle opens the main link, the clip's length at the corner.
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(alignment: Alignment.center, children: [
            // The status bar's icons, readable on the dark picture.
            const Positioned.fill(
              child: AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light, child: SizedBox.expand()),
            ),
            LayoutBuilder(
              builder: (context, size) =>
                  VideoThumb(
                      url: clip.picture, width: size.maxWidth, height: size.maxHeight, radius: 0, word: false),
            ),
            Semantics(
              button: true,
              label: _mainLabel,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => _open(context),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: colors.accent.withValues(alpha: 0.22), spreadRadius: 10),
                      BoxShadow(color: colors.accent.withValues(alpha: 0.5), blurRadius: 40),
                    ],
                  ),
                  // Only an audio link: headphones instead of a play mark.
                  child: Icon(clip.videoLink == null ? Icons.headphones_rounded : Icons.play_arrow_rounded,
                      size: 34, color: colors.onAccent),
                ),
              ),
            ),
            if (length != null)
              PositionedDirectional(
                end: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(6)),
                  child: Text(clock(length),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, height: 1.6)),
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(children: [
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      style: IconButton.styleFrom(
                        backgroundColor: glass,
                        foregroundColor: const Color(0xFFF4EFE6),
                        minimumSize: const Size(48, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.chevron_left), // mirrors in RTL: points back, to the right
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(color: glass, borderRadius: BorderRadius.circular(99)),
                        child: Text(crumb,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFF4EFE6), fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const Spacer(),
                    if (isAdmin)
                      IconButton(
                        tooltip: isHidden ? 'إظهار المقطع للمستخدمين' : 'إخفاء المقطع عن المستخدمين',
                        style: IconButton.styleFrom(
                          backgroundColor: glass,
                          foregroundColor: const Color(0xFFF4EFE6),
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: _savingVisibility ? null : () => _setPublished(isHidden),
                        icon: Icon(isHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        _EpisodeBar(clip: clip),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (isAdmin && isHidden) _HiddenBanner(onShow: _savingVisibility ? null : () => _setPublished(true)),
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, runSpacing: 4, children: [
              if (clip.isPlaylist)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.playlist_play_rounded, size: 20, color: colors.primary),
                  const SizedBox(width: 4),
                  Text('قائمة تشغيل كاملة',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.primary)),
                ])
              else
                Text('يبدأ ${clock(clip.startSec)}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.primary)),
              if (clip.endSec != null && !clip.isPlaylist)
                Text('ينتهي ${clock(clip.endSec!)}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.primary)),
            ]),
            const SizedBox(height: 6),
            Text(clip.title,
                style: const TextStyle(fontFamily: kDisplayFont, fontSize: 24, fontWeight: FontWeight.w800, height: 1.45)),
            if (sourceName != null || episode.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: colors.chip, borderRadius: BorderRadius.circular(14)),
                  child: sourceName == null
                      ? Icon(Icons.mic_none_rounded, color: colors.primary)
                      : Text(sourceName.characters.first,
                          style: const TextStyle(fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (sourceName != null)
                      Text(sourceName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    if (episode.isNotEmpty)
                      Text(episode, style: TextStyle(fontSize: 13, color: colors.muted, height: 1.5)),
                  ]),
                ),
              ]),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (length != null) Pill(text: minutesLabel(length), background: colors.chip, foreground: colors.ink),
              if (!clip.isPlaylist) // a playlist shows «قائمة تشغيل كاملة» above instead (N17)
                Pill(
                  text: clip.length.choice,
                  background: lengthColors(context, clip.length).$1,
                  foreground: lengthColors(context, clip.length).$2),
            ]),
            if (clip.summary != null) ...[
              const SizedBox(height: 12),
              Text(clip.summary!, style: TextStyle(fontSize: 16, height: 1.75, color: colors.body)),
            ],
            const SizedBox(height: 28),
        // One button per link: watch (play mark) for the video link, listen (headphones) for the audio link. The main
        // link (video, else audio) is filled, the other outlined; the line under them names the apps.
        for (final (i, link) in clip.ways.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          Semantics(
            label: watchSemantics(clip, link),
            button: true,
            excludeSemantics: true,
            child: i == 0
                ? FilledButton.icon(
                    onPressed: () => _open(context, link),
                    icon: LinkIcon(kind: link.kind, size: 22),
                    label: Text(watchLabel(clip, link)),
                  )
                : OutlinedButton.icon(
                    onPressed: () => _open(context, link),
                    icon: LinkIcon(kind: link.kind, size: 22),
                    label: Text(watchLabel(clip, link)),
                  ),
          ),
        ],
        const SizedBox(height: 10),
        ButtonRow(spacing: 10, children: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SuggestScreen(initialBabId: bab.id),
            )),
            child: const Text('اقترح مقطعًا'),
          ),
          OutlinedButton(
            onPressed: hasNext && !_loadingNext ? _next : null,
            child: _loadingNext
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
                : const Text('المقطع التالي'),
          ),
        ]),
        const SizedBox(height: 8),
        Text(openNote(clip),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: _allAtStart(clip) ? colors.muted : colors.pendingFg,
                fontWeight: _allAtStart(clip) ? FontWeight.normal : FontWeight.w600)),
          ]),
        ),
      ]),
      ),
    );
  }
}

/// Under the picture: the whole episode as a thin bar, with the chosen part lit in amber. Nothing when the episode's
/// length is unknown.
class _EpisodeBar extends StatelessWidget {
  const _EpisodeBar({required this.clip});

  final Clip clip;

  @override
  Widget build(BuildContext context) {
    final total = clip.video.durationSec;
    if (total == null || total <= 0 || clip.isPlaylist) return const SizedBox.shrink();
    final start = (clip.startSec / total).clamp(0.0, 1.0);
    final end = ((clip.endSec ?? total) / total).clamp(start, 1.0);
    return SizedBox(
      height: 6,
      child: LayoutBuilder(builder: (context, size) {
        return Stack(children: [
          Positioned.fill(child: ColoredBox(color: context.colors.chip)),
          PositionedDirectional(
            start: size.maxWidth * start,
            width: (size.maxWidth * (end - start)).clamp(3.0, size.maxWidth),
            top: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.colors.accent,
                boxShadow: [BoxShadow(color: context.colors.accent, blurRadius: 10)],
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

/// Admin only: says the clip on screen is hidden from users, with a button to show it again.
class _HiddenBanner extends StatelessWidget {
  const _HiddenBanner({required this.onShow});

  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
        decoration: BoxDecoration(color: context.colors.expiredBg, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.visibility_off_outlined, size: 20, color: context.colors.expiredFg),
            const SizedBox(width: 8),
            Expanded(
              child: Text('هذا المقطع مخفي عن المستخدمين. تراه لأنك مشرف.',
                  style: TextStyle(color: context.colors.expiredFg, height: 1.5)),
            ),
          ]),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(onPressed: onShow, child: const Text('إظهاره للمستخدمين')),
          ),
        ]),
      );
}
