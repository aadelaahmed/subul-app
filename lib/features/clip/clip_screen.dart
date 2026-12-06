import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/admin_api.dart';
import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../suggest/suggest_screen.dart';

/// One clip: what it is about, where it starts, and a button that opens the video at that moment.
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

  Future<void> _open(BuildContext context) async {
    final ok = await launchUrl(Uri.parse(clip.openUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح الفيديو.')));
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

  /// The watch button's text. Promises the start minute only when the link really opens there.
  static String watchLabel(Clip clip) {
    if (clip.startSec == 0) return 'شاهد المقطع';
    return clip.opensAtStart ? 'شاهد من الدقيقة ${clock(clip.startSec)}' : 'شاهد الفيديو';
  }

  /// The line under the buttons: where the video will open, and what to do when it can't jump there.
  static String openNote(Clip clip) {
    final where = clip.video.platform == 'youtube' ? 'في يوتيوب ' : '';
    if (clip.startSec == 0 || clip.opensAtStart) return 'يفتح $whereعند بداية الجزء المختار';
    return 'يفتح الفيديو من أوله. انتقل إلى الدقيقة ${clock(clip.startSec)} لتبدأ المقطع.';
  }

  @override
  Widget build(BuildContext context) {
    final length = clip.lengthSec;
    final range = clip.endSec == null ? 'من ${clock(clip.startSec)}' : '${clock(clip.startSec)} → ${clock(clip.endSec!)}';
    final hasNext = index + 1 < clips.length || widget.loadMore != null;
    final isAdmin = AppScope.of(context).session.isAdmin;
    final isHidden = _hidden.contains(clip.id);
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: Text('${bab.name} · ${index + 1} من ${_total > clips.length ? _total : clips.length}',
            style: TextStyle(fontSize: 14, color: colors.muted)),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: isHidden ? 'إظهار المقطع للمستخدمين' : 'إخفاء المقطع عن المستخدمين',
              onPressed: _savingVisibility ? null : () => _setPublished(isHidden),
              icon: Icon(isHidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        if (isAdmin && isHidden) _HiddenBanner(onShow: _savingVisibility ? null : () => _setPublished(true)),
        Semantics(
          button: true,
          label: clip.video.platform == 'youtube' ? 'شاهد في يوتيوب' : 'شاهد الفيديو',
          child: GestureDetector(
            onTap: () => _open(context),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(alignment: Alignment.center, children: [
                LayoutBuilder(
                  builder: (context, size) =>
                      VideoThumb(url: clip.video.thumbnailUrl, width: size.maxWidth, height: size.maxHeight, radius: 18),
                ),
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: colors.card.withValues(alpha: 0.9), shape: BoxShape.circle),
                  child: Icon(Icons.play_arrow_rounded, size: 36, color: colors.primary),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(clip.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.5)),
        if (clip.source != null || clip.video.title != null) ...[
          const SizedBox(height: 6),
          Text([clip.source?.name, clip.video.title].whereType<String>().join(' · '),
              style: TextStyle(fontSize: 13, color: colors.muted)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pill(
              text: clip.length.choice,
              background: lengthColors(context, clip.length).$1,
              foreground: lengthColors(context, clip.length).$2),
          Pill(text: range, background: colors.acceptedBg, foreground: colors.acceptedFg, ltr: true),
          if (length != null)
            Pill(text: minutesLabel(length), background: colors.pendingBg, foreground: colors.pendingFg),
        ]),
        if (clip.summary != null) ...[
          const SizedBox(height: 14),
          Text(clip.summary!, style: TextStyle(fontSize: 15, height: 1.8, color: colors.body)),
        ],
        const SizedBox(height: 28),
        FilledButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(watchLabel(clip)),
        ),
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
                fontSize: 12,
                color: clip.opensAtStart ? colors.muted : colors.pendingFg,
                fontWeight: clip.opensAtStart ? FontWeight.normal : FontWeight.w600)),
      ]),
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
