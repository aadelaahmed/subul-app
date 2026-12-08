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
      navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ClipScreen(
            bab: bab,
            clips: clips,
            index: index + 1,
            total: widget.total,
            loadMore: widget.loadMore,
            hidden: _hidden,
            onVisibilityChanged: widget.onVisibilityChanged,
          ),
        ),
      );
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('هذا آخر مقطع في الباب.')));
    }
  }

  /// Opens one of the clip's links (the main one by default) in its app: YouTube, SoundCloud, Spotify...
  Future<void> _open(BuildContext context, [ClipLink? link]) async {
    final target = link ?? clip.ways.first;
    final ok = await launchUrl(Uri.parse(target.openUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(target.isAudio ? 'تعذّر فتح الرابط السمعي.' : 'تعذّر فتح الفيديو.')));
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
      messenger.showSnackBar(
        published
            ? const SnackBar(content: Text('المقطع ظاهر للمستخدمين الآن.'))
            : SnackBar(
                content: const Text('أُخفي المقطع عن المستخدمين.'),
                action: SnackBarAction(label: 'تراجع', onPressed: () => _applyPublished(admin, messenger, id, true)),
              ),
      );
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
    if (l.isAudio) {
      if (clip.startSec == 0) return 'استمع إلى المقطع';
      return l.opensAtStart ? 'استمع من الدقيقة ${clock(clip.startSec)}' : 'استمع إلى التسجيل';
    }
    if (clip.startSec == 0) return 'شاهد المقطع';
    return l.opensAtStart ? 'شاهد من الدقيقة ${clock(clip.startSec)}' : 'شاهد الفيديو';
  }

  /// What a screen reader says for a link button: its text and the app it opens in.
  static String watchSemantics(Clip clip, ClipLink link) =>
      isNamedSite(link.site) ? '${watchLabel(clip, link)}، في ${siteName(link.site)}' : watchLabel(clip, link);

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
    return Scaffold(
      body: PageBody(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Back, where you are in the bab, and (admins) show / hide, in a row under the band (Riwaq).
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  const ArchBackButton(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      crumb,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.muted),
                    ),
                  ),
                  if (isAdmin)
                    IconButton(
                      tooltip: isHidden ? 'إظهار المقطع للمستخدمين' : 'إخفاء المقطع عن المستخدمين',
                      style: archIconButton(context),
                      onPressed: _savingVisibility ? null : () => _setPublished(isHidden),
                      icon: Icon(isHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    ),
                ],
              ),
            ),
            // The picture in a tall arch, ringed like a mihrab; the lantern-lit play button opens the main link. No wider
            // than a large phone's: on a tablet or the web it would push the title off the screen.
            Padding(
              padding: const EdgeInsets.fromLTRB(40, 16, 40, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: LayoutBuilder(
                      builder: (context, size) {
                        final w = size.maxWidth, h = size.maxHeight;
                        final shape = ArchBorder(rise: (w / 2).clamp(0.0, h * 0.6), foot: 20);
                        return DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: shape,
                            // Painted in order: the thin outer line first, then the card-coloured ring over it.
                            shadows: [
                              BoxShadow(color: colors.field, spreadRadius: 7.5),
                              BoxShadow(color: colors.card, spreadRadius: 6),
                            ],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              ClipPath(
                                clipper: ShapeBorderClipper(shape: shape),
                                child: VideoThumb(url: clip.picture, width: w, height: h, radius: 0, word: false),
                              ),
                              Positioned(
                                top: h * 0.56 - 36,
                                child: Semantics(
                                  button: true,
                                  label: _mainLabel,
                                  excludeSemantics: true,
                                  child: GestureDetector(
                                    onTap: () => _open(context),
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        color: colors.lamp,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(color: colors.lamp.withValues(alpha: 0.25), spreadRadius: 9),
                                        ],
                                      ),
                                      // Only an audio link: headphones instead of a play mark.
                                      child: Icon(
                                        clip.videoLink == null ? Icons.headphones_rounded : Icons.play_arrow_rounded,
                                        size: 34,
                                        color: const Color(0xFF1A1206),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (length != null)
                                PositionedDirectional(
                                  end: 14,
                                  bottom: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC000000),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      clock(length),
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        height: 1.6,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EpisodeBar(clip: clip),
                  const SizedBox(height: 8),
                  if (isAdmin && isHidden) _HiddenBanner(onShow: _savingVisibility ? null : () => _setPublished(true)),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        'يبدأ ${clock(clip.startSec)}',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.primary),
                      ),
                      if (clip.endSec != null)
                        Text(
                          'ينتهي ${clock(clip.endSec!)}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.primary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    clip.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: kDisplayFont,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: colors.ink,
                    ),
                  ),
                  if (sourceName != null || episode.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [?sourceName, if (episode.isNotEmpty) episode].join(' · '),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: colors.muted, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (length != null)
                        Pill(text: minutesLabel(length), background: colors.chip, foreground: colors.ink),
                      Pill(
                        text: clip.length.choice,
                        background: lengthColors(context, clip.length).$1,
                        foreground: lengthColors(context, clip.length).$2,
                      ),
                    ],
                  ),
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
                  ButtonRow(
                    spacing: 10,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).push(MaterialPageRoute<void>(builder: (_) => SuggestScreen(initialBabId: bab.id))),
                        child: const Text('اقترح مقطعًا'),
                      ),
                      OutlinedButton(
                        onPressed: hasNext && !_loadingNext ? _next : null,
                        child: _loadingNext
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
                            : const Text('المقطع التالي'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    openNote(clip),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: _allAtStart(clip) ? colors.muted : colors.pendingFg,
                      fontWeight: _allAtStart(clip) ? FontWeight.normal : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Under the picture: the whole episode as a thin bar, with the chosen part in turquoise. Nothing when the episode's
/// length is unknown.
class _EpisodeBar extends StatelessWidget {
  const _EpisodeBar({required this.clip});

  final Clip clip;

  @override
  Widget build(BuildContext context) {
    final total = clip.video.durationSec;
    if (total == null || total <= 0) return const SizedBox.shrink();
    final start = (clip.startSec / total).clamp(0.0, 1.0);
    final end = ((clip.endSec ?? total) / total).clamp(start, 1.0);
    return SizedBox(
      height: 6,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LayoutBuilder(
          builder: (context, size) {
            return Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: context.colors.chip)),
                PositionedDirectional(
                  start: size.maxWidth * start,
                  width: (size.maxWidth * (end - start)).clamp(3.0, size.maxWidth),
                  top: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: context.colors.tile, borderRadius: BorderRadius.circular(99)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.visibility_off_outlined, size: 20, color: context.colors.expiredFg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'هذا المقطع مخفي عن المستخدمين. تراه لأنك مشرف.',
                style: TextStyle(color: context.colors.expiredFg, height: 1.5),
              ),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(onPressed: onShow, child: const Text('إظهاره للمستخدمين')),
        ),
      ],
    ),
  );
}
