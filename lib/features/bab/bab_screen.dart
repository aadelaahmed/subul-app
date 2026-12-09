import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../clip/clip_screen.dart';
import '../suggest/suggest_screen.dart';

/// One bab (design 9 «السراج» in colour, with the layout of design 6 «الرفوف», screen 3; Adel, 8 Dec): a header block
/// with the bab's name, who it is for and «شغّل أول مقطع», then its clips in the admin's order, loaded page by page, each
/// row with its picture at the side. When the bab has
/// clips of more than one length, chips on top list only one kind.
class BabScreen extends StatefulWidget {
  const BabScreen({super.key, required this.bab});

  final Bab bab;

  @override
  State<BabScreen> createState() => _BabScreenState();
}

class _BabScreenState extends State<BabScreen> {
  final _scroll = ScrollController();
  final List<Clip> _clips = [];

  /// Clips an admin hid from the clip screen while this list was open: marked here until the next load.
  final Set<int> _hidden = {};
  late Bab _bab = widget.bab;
  String? _cursor;
  bool _loading = false;
  bool _done = false;
  Object? _error;

  /// Null: every clip. Otherwise only that length.
  ClipLength? _length;

  /// Bumped when the filter changes, so a page asked for under the old filter is thrown away.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _loadMore();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadMore() async {
    if (_loading || _done || !mounted) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AppScope.of(context).api.babClips(_bab.slug, length: _length, cursor: _cursor);
      if (!mounted || generation != _generation) return;
      setState(() {
        _bab = page.bab;
        _clips.addAll(page.items);
        _cursor = page.nextCursor;
        _done = !page.hasMore;
      });
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Starts the list again with only [length] clips (null: all). The loader row asks for the first page.
  void _filter(ClipLength? length) {
    if (length == _length) return;
    setState(() {
      _length = length;
      _generation++;
      _clips.clear();
      _cursor = null;
      _done = false;
      _error = null;
    });
  }

  void _openClip(int index) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ClipScreen(
          bab: _bab,
          clips: _clips,
          index: index,
          total: _bab.countOf(_length),
          loadMore: _done ? null : _loadMoreForClip,
          hidden: _hidden,
          onVisibilityChanged: (_, _) {
            if (mounted) setState(() {});
          },
        ),
      ));

  /// For the clip screen's "next": waits for a page already on its way, else fetches one.
  Future<void> _loadMoreForClip() async {
    while (_loading) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!_done) await _loadMore();
  }


  String get _countLine => '${clipsLabel(_bab.clipCount)} · بترتيب المشرف';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(
          child: _BabHero(
            bab: _bab,
            countLine: _countLine,
            onPlayFirst: _clips.isEmpty ? null : () => _openClip(0),
          ),
        ),
        if (_bab.hasSeveralLengths || _length != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: LengthFilter(bab: _bab, value: _length, onChanged: _filter),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          sliver: SliverList.separated(
            itemCount: _clips.length + 1,
            separatorBuilder: (context, index) => const SizedBox(height: 14),
            itemBuilder: (context, i) {
              if (i < _clips.length) {
                return ClipCard(clip: _clips[i], hidden: _hidden.contains(_clips[i].id), onTap: () => _openClip(i));
              }
              if (_error != null) return ErrorView(error: _error!, onRetry: _loadMore);
              if (_done) {
                if (_clips.isNotEmpty) return const SizedBox.shrink();
                return EmptyView(
                    message: switch (_length) {
                  null => 'لا توجد مقاطع في هذا الباب بعد. كن أول من يقترح.',
                  ClipLength.short => 'لا توجد مقاطع قصيرة في هذا الباب الآن.',
                  ClipLength.medium => 'لا توجد مقاطع متوسطة في هذا الباب الآن.',
                  ClipLength.long => 'لا توجد فيديوهات طويلة في هذا الباب الآن.',
                });
              }
              // The loader row is on screen: fetch the next page (a short list never scrolls).
              WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
              return const LoadingView();
            },
          ),
        ),
      ]),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: colors.ground, border: Border(top: BorderSide(color: colors.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SuggestScreen(initialBabId: _bab.id),
              )),
              icon: const Icon(Icons.add),
              label: const Text('اقترح مقطعًا لهذا الباب'),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bab page's header block (design 6 «الرفوف», screen 3, in Siraj's navy and amber): back, «باب», the name, who
/// it is for, and a lit «شغّل أول مقطع» beside the count. Rounded at the bottom, with the lamp's glow.
class _BabHero extends StatelessWidget {
  const _BabHero({required this.bab, required this.countLine, required this.onPlayFirst});

  final Bab bab;
  final String countLine;

  /// Null until the first clip has arrived.
  final VoidCallback? onPlayFirst;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.hero,
          gradient: RadialGradient(
            center: const Alignment(0, -1.2),
            radius: 1.1,
            colors: [colors.accent.withValues(alpha: 0.28), colors.hero],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xB80B1220),
                    foregroundColor: colors.heroText,
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left), // mirrors in RTL: points back, to the right
                ),
              ),
              const SizedBox(height: 10),
              Text('باب', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: colors.accent)),
              Text(bab.name,
                  style: TextStyle(
                      fontFamily: kDisplayFont, fontSize: 30, fontWeight: FontWeight.w800, height: 1.4, color: colors.heroText)),
              if ((bab.description ?? '').isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(bab.description!, style: TextStyle(fontSize: 16, height: 1.6, color: colors.heroMuted)),
              ],
              const SizedBox(height: 16),
              Wrap(spacing: 14, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    disabledBackgroundColor: colors.accent.withValues(alpha: 0.45),
                    disabledForegroundColor: colors.onAccent,
                  ),
                  onPressed: onPlayFirst,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('شغّل أول مقطع'),
                ),
                Text(countLine, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.heroText)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// الكل · قصيرة · متوسطة · طويلة, each with its count; a length with no clips here has no chip.
/// Wraps to a second line when the row is too narrow. The chosen one is lit amber.
class LengthFilter extends StatelessWidget {
  const LengthFilter({super.key, required this.bab, required this.value, required this.onChanged});

  final Bab bab;
  final ClipLength? value;
  final ValueChanged<ClipLength?> onChanged;

  static String label(ClipLength? length) => length?.plural ?? 'الكل';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final length in <ClipLength?>[null, ...ClipLength.values.where((l) => bab.countOf(l) > 0 || l == value)])
        ChoiceChip(
          label: Text('${label(length)} ${bab.countOf(length)}'),
          labelStyle: TextStyle(
            fontSize: 14,
            fontWeight: value == length ? FontWeight.w800 : FontWeight.w500,
            color: value == length ? colors.onAccent : colors.ink,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          selected: value == length,
          showCheckmark: false,
          onSelected: (_) => onChanged(length),
        ),
    ]);
  }
}

/// A clip in a bab's list (design 6's row, in Siraj's colours): its picture at the side with its length and the
/// chosen part marked on the episode, then the title, source and start, its length tag and watch / listen icons.
class ClipCard extends StatelessWidget {
  const ClipCard({super.key, required this.clip, required this.onTap, this.hidden = false});

  final Clip clip;
  final VoidCallback onTap;

  /// An admin hid it: still listed for them, faded and marked.
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final length = clip.lengthSec;
    final meta = [
      if (hidden) 'مخفي عن المستخدمين',
      if (clip.source != null) clip.source!.name,
      clip.isPlaylist ? 'قائمة تشغيل كاملة' : 'يبدأ عند ${clock(clip.startSec)}',
    ].join(' · ');
    final row = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LayoutBuilder(builder: (context, _) {
              final width = (MediaQuery.sizeOf(context).width * 0.34).clamp(96.0, 150.0);
              return SizedBox(
                width: width,
                height: width * 9 / 16 + 4,
                child: Stack(children: [
                  VideoThumb(
                      url: clip.picture,
                      width: width,
                      height: width * 9 / 16 + 4,
                      radius: 18,
                      label: length == null ? null : clock(length)),
                  PartBar(clip: clip, rounded: true),
                ]),
              );
            }),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(clip.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: kDisplayFont, fontSize: 16, fontWeight: FontWeight.w700, height: 1.5)),
                const SizedBox(height: 2),
                Text(meta, style: TextStyle(fontSize: 13, color: colors.muted, height: 1.5)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (clip.isPlaylist) const PlaylistTag() else LengthTag(length: clip.length),
                  // Where it can be watched or listened to: people looking for audio see it at a glance.
                  if (clip.links.isNotEmpty) LinkMarks(links: clip.links),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
    return hidden ? Opacity(opacity: 0.6, child: row) : row;
  }
}

/// Where the chosen part sits in the whole episode: a thin bar along the bottom of a picture with the part lit in
/// amber (Siraj). Nothing when the episode's length is unknown.
class PartBar extends StatelessWidget {
  const PartBar({super.key, required this.clip, this.rounded = false, this.height = 5});

  final Clip clip;
  final bool rounded;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = clip.video.durationSec;
    if (total == null || total <= 0) return const SizedBox.shrink();
    final start = (clip.startSec / total).clamp(0.0, 1.0);
    final end = ((clip.endSec ?? total) / total).clamp(start, 1.0);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: height,
      child: ClipRRect(
        borderRadius: rounded ? const BorderRadius.vertical(bottom: Radius.circular(18)) : BorderRadius.zero,
        child: LayoutBuilder(builder: (context, size) {
          return Stack(children: [
            Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.38))),
            // The episode runs right to left, like the Arabic it is spoken in.
            PositionedDirectional(
              start: size.maxWidth * start,
              width: (size.maxWidth * (end - start)).clamp(3.0, size.maxWidth),
              top: 0,
              bottom: 0,
              child: const ColoredBox(color: Color(0xFFF5B841)),
            ),
          ]);
        }),
      ),
    );
  }
}
