import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';
import '../suggest/suggest_screen.dart';

/// One clip: what it is about, where it starts, and a button that opens the video at that moment.
class ClipScreen extends StatefulWidget {
  const ClipScreen({super.key, required this.bab, required this.clips, required this.index, this.loadMore});

  final Bab bab;

  /// The bab's clips loaded so far, so "next" works without another call.
  final List<Clip> clips;
  final int index;

  /// Fetches the bab's next page into [clips]; null when every clip is already loaded.
  final Future<void> Function()? loadMore;

  @override
  State<ClipScreen> createState() => _ClipScreenState();
}

class _ClipScreenState extends State<ClipScreen> {
  bool _loadingNext = false;

  Bab get bab => widget.bab;
  List<Clip> get clips => widget.clips;
  int get index => widget.index;
  Clip get clip => clips[index];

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
        builder: (_) => ClipScreen(bab: bab, clips: clips, index: index + 1, loadMore: widget.loadMore),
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
    return Scaffold(
      appBar: AppBar(
        title: Text('${bab.name} · ${index + 1} من ${bab.clipCount > clips.length ? bab.clipCount : clips.length}',
            style: const TextStyle(fontSize: 14, color: SubulColors.muted)),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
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
                  decoration: const BoxDecoration(color: Color(0xE6FFFFFF), shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, size: 36, color: SubulColors.primary),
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
              style: const TextStyle(fontSize: 13, color: SubulColors.muted)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pill(text: range, background: SubulColors.acceptedBg, foreground: SubulColors.acceptedFg, ltr: true),
          if (length != null)
            Pill(text: minutesLabel(length), background: SubulColors.pendingBg, foreground: SubulColors.pendingFg),
        ]),
        if (clip.summary != null) ...[
          const SizedBox(height: 14),
          Text(clip.summary!, style: const TextStyle(fontSize: 15, height: 1.8, color: Color(0xFF36423E))),
        ],
        const SizedBox(height: 28),
        FilledButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(watchLabel(clip)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SuggestScreen(initialBabId: bab.id),
              )),
              child: const Text('اقترح مقطعًا'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: hasNext && !_loadingNext ? _next : null,
              child: _loadingNext
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
                  : const Text('المقطع التالي'),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text(openNote(clip),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12,
                color: clip.opensAtStart ? SubulColors.muted : SubulColors.pendingFg,
                fontWeight: clip.opensAtStart ? FontWeight.normal : FontWeight.w600)),
      ]),
    );
  }
}
