import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../clip/clip_screen.dart';
import '../suggest/suggest_screen.dart';

/// One bab: its description and its clips in the admin's order, loaded page by page. When the bab has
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

  // Sizes only (the header is measured with them); the colors come from the theme where they're drawn.
  static const _descriptionStyle = TextStyle(fontSize: 14, height: 1.6);
  static const _countStyle = TextStyle(fontSize: 12.5);

  String get _countLine => '${clipsLabel(_bab.clipCount)} · بترتيب المشرف';

  /// Tall enough for the description (up to 3 lines) and the count line as they really lay out at
  /// this width and font size; a fixed 200 overflowed with a long description or large text.
  double _headerHeight(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - 40;
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle(); // what the app bar's Material uses
    double measure(String text, TextStyle style, {int? maxLines}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: base.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final description = _bab.description == null ? 0.0 : measure(_bab.description!, _descriptionStyle, maxLines: 3) + 6;
    return 96 + description + measure(_countLine, _countStyle) + 16 + 4;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: CustomScrollView(controller: _scroll, slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: _headerHeight(context),
          backgroundColor: colors.hero,
          foregroundColor: colors.heroText,
          title: Text(_bab.name, style: const TextStyle(fontFamily: kDisplayFont, fontWeight: FontWeight.w700)),
          flexibleSpace: FlexibleSpaceBar(
            collapseMode: CollapseMode.pin,
            background: Padding(
              padding: const EdgeInsets.fromLTRB(20, 96, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                if (_bab.description != null) ...[
                  Text(_bab.description!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: _descriptionStyle.copyWith(color: Color.lerp(colors.heroText, colors.heroMuted, 0.5))),
                  const SizedBox(height: 6),
                ],
                Text(_countLine, style: _countStyle.copyWith(color: colors.heroMuted)),
              ]),
            ),
          ),
        ),
        if (_bab.hasSeveralLengths || _length != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: LengthFilter(bab: _bab, value: _length, onChanged: _filter),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          sliver: SliverList.separated(
            itemCount: _clips.length + 1,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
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
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: colors.ink),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => SuggestScreen(initialBabId: _bab.id),
          )),
          icon: const Icon(Icons.add),
          label: const Text('اقترح مقطعًا لهذا الباب'),
        ),
      ),
    );
  }
}

/// الكل · قصيرة · متوسطة · طويلة, each with its count; a length with no clips here has no chip.
/// Wraps to a second line when the row is too narrow.
class LengthFilter extends StatelessWidget {
  const LengthFilter({super.key, required this.bab, required this.value, required this.onChanged});

  final Bab bab;
  final ClipLength? value;
  final ValueChanged<ClipLength?> onChanged;

  static String label(ClipLength? length) => length?.plural ?? 'الكل';

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final length in <ClipLength?>[null, ...ClipLength.values.where((l) => bab.countOf(l) > 0 || l == value)])
          ChoiceChip(
            avatar: length == null ? null : Icon(lengthIcon(length), size: 16),
            label: Text('${label(length)} (${bab.countOf(length)})'),
            selected: value == length,
            showCheckmark: false,
            onSelected: (_) => onChanged(length),
          ),
      ]);
}

/// A clip in a list: thumbnail with its length, title, its length tag, watch / listen icons, source and start time.
class ClipCard extends StatelessWidget {
  const ClipCard({super.key, required this.clip, required this.onTap, this.hidden = false});

  final Clip clip;
  final VoidCallback onTap;

  /// An admin hid it: still listed for them, faded and marked.
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final length = clip.lengthSec;
    final meta = [
      if (hidden) 'مخفي عن المستخدمين',
      if (clip.source != null) clip.source!.name,
      'يبدأ عند ${clock(clip.startSec)}',
    ].join(' · ');
    final card = Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            VideoThumb(url: clip.video.thumbnailUrl, width: 112, height: 64, label: length == null ? null : clock(length)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(clip.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.45)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  LengthTag(length: clip.length),
                  // Where it can be watched or listened to: people looking for audio see it at a glance.
                  if (clip.links.isNotEmpty) LinkMarks(links: clip.links),
                  Text(meta, style: TextStyle(fontSize: 12, color: context.colors.muted)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
    return hidden ? Opacity(opacity: 0.6, child: card) : card;
  }
}
