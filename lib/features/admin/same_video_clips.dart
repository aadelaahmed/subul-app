import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../models/models.dart';

/// «مقاطع من هذا الفيديو» on the review page (doc 41): the clips we already have from the suggestion's links, to compare
/// before deciding. One video often holds several clips, for other minutes and other abwab, so the episode is drawn as
/// lanes: the suggestion's minutes in amber on top, then one lane per clip, numbered as in the rows under it. Each row
/// says the clip's minutes, its abwab and whether users see it; picking a row attaches the suggestion to that clip,
/// and «افتح المقطع» opens it (back returns here as it was).
class SameVideoClips extends StatelessWidget {
  const SameVideoClips({
    super.key,
    required this.clips,
    required this.suggestionStart,
    required this.suggestionEnd,
    required this.episodeSec,
    required this.onOpen,
  });

  final List<ExistingClip> clips;
  final int? suggestionStart;
  final int? suggestionEnd;

  /// The episode's length when the link told us; otherwise the bar ends at the latest minute known.
  final int? episodeSec;
  final ValueChanged<int> onOpen;

  static const title = 'مقاطع من هذا الفيديو';
  static const newClipLabel = 'مقطع جديد';
  static const openLabel = 'افتح المقطع';

  /// «34:00 – 41:00», «من 34:00» or «من البداية».
  static String times(int start, int? end) => end != null
      ? '${clock(start)} – ${clock(end)}'
      : start > 0
          ? 'من ${clock(start)}'
          : 'من البداية';

  /// The clips the suggestion's minutes run into, by their number (1-based, as drawn).
  List<int> overlapping() {
    final from = suggestionStart ?? 0, to = suggestionEnd;
    return [
      for (var i = 0; i < clips.length; i++)
        if ((to == null || clips[i].startSec < to) && (clips[i].endSec == null || from < clips[i].endSec!)) i + 1,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final known = [
      episodeSec ?? 0,
      suggestionStart ?? 0,
      suggestionEnd ?? 0,
      for (final c in clips) ...[c.startSec, c.endSec ?? 0],
      for (final c in clips) c.durationSec ?? 0,
    ];
    final total = known.reduce((a, b) => a > b ? a : b);
    final overlaps = overlapping();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$title (${clips.length})', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: colors.ink)),
      const SizedBox(height: 10),
      if (total > 0) ...[
        _Lane(
          label: const Icon(Icons.lightbulb_outline, size: 16),
          start: suggestionStart ?? 0,
          end: suggestionEnd ?? total,
          total: total,
          color: colors.accent,
          semantics: 'الاقتراح: ${times(suggestionStart ?? 0, suggestionEnd)}',
        ),
        for (var i = 0; i < clips.length; i++)
          _Lane(
            label: Text('${i + 1}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: colors.ink)),
            start: clips[i].startSec,
            end: clips[i].endSec ?? total,
            total: total,
            color: clips[i].published ? colors.muted : colors.field,
            semantics: 'المقطع ${i + 1}: ${times(clips[i].startSec, clips[i].endSec)}',
          ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 30),
          // A Wrap: at large text on a small phone the end time goes under the start instead of overflowing. The scale's
          // labels grow at most to 130%: the minutes are in the rows below at full size.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
              Text('0:00', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: colors.muted)),
              Text(clock(total), textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: colors.muted)),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          overlaps.isEmpty
              ? 'دقائق الاقتراح لا تتداخل مع مقطع موجود.'
              : 'دقائق الاقتراح تتداخل مع ${overlaps.length == 1 ? 'المقطع ${overlaps.first}' : 'المقاطع ${overlaps.join('، ')}'}.',
          style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: overlaps.isEmpty ? colors.muted : colors.pendingFg),
        ),
        const SizedBox(height: 4),
      ],
      RadioListTile<int?>(value: null, contentPadding: EdgeInsets.zero, title: const Text(newClipLabel)),
      for (var i = 0; i < clips.length; i++)
        RadioListTile<int?>(
          value: clips[i].clipId,
          contentPadding: EdgeInsets.zero,
          title: Text('${i + 1}. أضِفه إلى: ${clips[i].title}'),
          subtitle: Text(
            [
              times(clips[i].startSec, clips[i].endSec),
              if (clips[i].babs.isNotEmpty) clips[i].babs.join('، '),
              if (!clips[i].published) 'مخفي',
            ].join(' · '),
            style: TextStyle(color: colors.muted, height: 1.5),
          ),
          secondary: IconButton(
            tooltip: openLabel,
            icon: const Icon(Icons.open_in_new),
            onPressed: () => onOpen(clips[i].clipId),
          ),
        ),
    ]);
  }
}

/// One row of the episode bar: a label at the start, the stretch [start]–[end] of [total] in [color].
class _Lane extends StatelessWidget {
  const _Lane({
    required this.label,
    required this.start,
    required this.end,
    required this.total,
    required this.color,
    required this.semantics,
  });

  final Widget label;
  final int start;
  final int end;
  final int total;
  final Color color;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final from = (start / total).clamp(0.0, 1.0);
    final to = (end / total).clamp(from, 1.0);
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          SizedBox(width: 24, child: Center(child: label)),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 10,
              child: LayoutBuilder(builder: (context, size) {
                return Stack(children: [
                  Positioned.fill(
                    child: DecoratedBox(
                        decoration:
                            BoxDecoration(color: context.colors.chip, borderRadius: BorderRadius.circular(5))),
                  ),
                  PositionedDirectional(
                    start: size.maxWidth * from,
                    width: (size.maxWidth * (to - from)).clamp(4.0, size.maxWidth),
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
                  ),
                ]);
              }),
            ),
          ),
        ]),
      ),
    );
  }
}

/// «أضِفه إلى مقطع آخر» (doc 41): the admin finds the clip the suggestion belongs to with the admin search, for the same
/// episode under another link (a SoundCloud link of a clip we have from YouTube). Returns the chosen clip, or null.
class ClipPickerDialog extends StatefulWidget {
  const ClipPickerDialog({super.key, this.initialQuery = '', this.title = ClipPickerDialog.attachTitle});

  final String initialQuery;

  /// What the dialog is for: attaching a suggestion (the default) or the clip a broadcast opens (N18).
  final String title;

  static const attachTitle = 'أضِفه إلى مقطع موجود';


  @override
  State<ClipPickerDialog> createState() => _ClipPickerDialogState();
}

class _ClipPickerDialogState extends State<ClipPickerDialog> {
  late final _query = TextEditingController(text: widget.initialQuery);
  Timer? _wait;
  Future<AdminSearch>? _found;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_found == null && _query.text.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final q = _query.text.trim();
    final found = q.isEmpty ? null : AppScope.of(context).admin.search(q, limit: 10);
    setState(() {
      _found = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ابحث بعنوان المقطع أو رابطه. يُضاف إليه ما ينقصه من رابطي الاقتراح.',
            style: TextStyle(color: colors.muted, height: 1.5)),
        const SizedBox(height: 10),
        TextField(
          controller: _query,
          autofocus: widget.initialQuery.isEmpty,
          decoration: const InputDecoration(labelText: 'بحث', prefixIcon: Icon(Icons.search)),
          onChanged: (_) {
            _wait?.cancel();
            _wait = Timer(const Duration(milliseconds: 350), _search);
          },
        ),
        const SizedBox(height: 8),
        if (_found != null)
          FutureBuilder<AdminSearch>(
            future: _found,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LoadingView();
              if (snap.hasError) {
                return Text(errorMessage(snap.error!), style: TextStyle(color: colors.error));
              }
              final hits = snap.data!.clips;
              if (hits.isEmpty) return Text('لم نجد مقطعًا.', style: TextStyle(color: colors.muted));
              return Column(children: [
                for (final h in hits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(h.clip.title),
                    subtitle: Text(
                      [
                        SameVideoClips.times(h.clip.startSec, h.clip.endSec),
                        if (h.babs.isNotEmpty) h.babs.map((b) => b.name).join('، '),
                        if (!h.published) 'مخفي',
                      ].join(' · '),
                      style: TextStyle(color: colors.muted),
                    ),
                    onTap: () => Navigator.pop(context, h),
                  ),
              ]);
            },
          ),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء'))],
    );
  }
}
