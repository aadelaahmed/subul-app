import 'package:material_ui/material_ui.dart';

import '../app/length_bands.dart';
import '../app/theme.dart';
import '../models/models.dart';
import 'messages.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
}

/// A failed load: the reason in Arabic and a retry button.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_outlined, size: 40, color: context.colors.muted),
          const SizedBox(height: 12),
          Text(errorMessage(error), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.6)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ]),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.message, this.icon = Icons.inbox_outlined});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: context.colors.muted),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: context.colors.muted, height: 1.6)),
        ]),
      );
}

/// A small rounded label, e.g. a suggestion's status.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.text, required this.background, required this.foreground, this.ltr = false});

  final String text;
  final Color background;
  final Color foreground;

  /// Times like "41:05 → 48:15" read left to right.
  final bool ltr;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            textDirection: ltr ? TextDirection.ltr : null,
            style: TextStyle(color: foreground, fontSize: 13, fontWeight: FontWeight.w600)),
      );
}

/// The video's thumbnail, or a calm placeholder with a play mark.
class VideoThumb extends StatelessWidget {
  const VideoThumb({super.key, this.url, required this.width, required this.height, this.radius = 10, this.label});

  final String? url;
  final double width;
  final double height;
  final double radius;

  /// Shown at the corner, e.g. the clip's length.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: context.colors.thumb,
      alignment: Alignment.center,
      child: Icon(Icons.play_arrow_rounded, color: context.colors.primary, size: 30),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(fit: StackFit.expand, children: [
          if (url == null)
            placeholder
          else
            Image.network(url!, fit: BoxFit.cover, errorBuilder: (context, error, stack) => placeholder),
          if (label != null)
            PositionedDirectional(
              bottom: 5,
              end: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: const Color(0xD11F2A27), borderRadius: BorderRadius.circular(6)),
                child: Text(label!,
                    textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A text field counter that stays hidden until the text is near [maxLength] (last 10%), so forms
/// stay quiet but nobody is cut off by surprise. Use as `buildCounter: nearLimitCounter`.
Widget? nearLimitCounter(BuildContext context,
    {required int currentLength, required bool isFocused, required int? maxLength}) {
  if (maxLength == null || currentLength < maxLength * 0.9) return null;
  return Text('$currentLength / $maxLength');
}

/// Buttons side by side, or stacked full width when side by side would squeeze them: on a narrow
/// screen or with a large font setting. [flex] gives each button's share of the row (0 = its own
/// width); by default they share it equally.
class ButtonRow extends StatelessWidget {
  const ButtonRow({super.key, required this.children, this.flex, this.minWidth = 260, this.spacing = 8});

  final List<Widget> children;
  final List<int>? flex;

  /// The narrowest row (in unscaled logical pixels) that still keeps the buttons side by side.
  final double minWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth / scale < minWidth) {
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            children[i],
          ],
        ]);
      }
      return Row(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          if ((flex?[i] ?? 1) == 0) children[i] else Expanded(flex: flex?[i] ?? 1, child: children[i]),
        ],
      ]);
    });
  }
}

IconData lengthIcon(ClipLength length) => switch (length) {
      ClipLength.short => Icons.bolt_rounded,
      ClipLength.medium => Icons.timelapse_rounded,
      ClipLength.long => Icons.video_library_outlined,
    };

/// The tag's colours for each length, all readable in both themes (see appearance_test).
(Color, Color) lengthColors(BuildContext context, ClipLength length) {
  final c = context.colors;
  return switch (length) {
    ClipLength.short => (c.thumb, c.primary),
    ClipLength.medium => (c.pendingBg, c.pendingFg),
    ClipLength.long => (c.chip, c.body),
  };
}

/// The small "قصير" / "متوسط" / "طويل" tag on a clip card and in lists. With [onChanged] (admins) it
/// opens a menu of the three lengths, marked with a small arrow.
class LengthTag extends StatelessWidget {
  const LengthTag({super.key, required this.length, this.onChanged});

  final ClipLength length;
  final ValueChanged<ClipLength>? onChanged;

  static const changeLabel = 'غيّر نوع المقطع';

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = lengthColors(context, length);
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(lengthIcon(length), size: 13, color: foreground),
        const SizedBox(width: 3),
        // Flexible: in a narrow list row at the largest text the word fades instead of overflowing.
        Flexible(
          child: Text(length.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: foreground)),
        ),
        if (onChanged != null) ...[
          const SizedBox(width: 1),
          Icon(Icons.arrow_drop_down_rounded, size: 16, color: foreground),
        ],
      ]),
    );
    if (onChanged == null) return tag;
    return PopupMenuButton<ClipLength>(
      tooltip: changeLabel,
      initialValue: length,
      onSelected: (l) {
        if (l != length) onChanged!(l);
      },
      itemBuilder: (context) => [
        for (final l in ClipLength.values)
          PopupMenuItem(
            value: l,
            child: Row(children: [
              Icon(lengthIcon(l), size: 18),
              const SizedBox(width: 8),
              Text(l.choice),
            ]),
          ),
      ],
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: tag),
    );
  }
}

/// Pick short, medium or long: three options one above the other, each with what it means.
/// [value] null means nothing picked yet; [error] replaces [helper].
class LengthChoice extends StatelessWidget {
  const LengthChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'نوع المقطع',
    this.helper,
    this.error,
  });

  final ClipLength? value;
  final ValueChanged<ClipLength>? onChanged;
  final String label;
  final String? helper;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final note = error ?? helper;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      for (final l in ClipLength.values) ...[
        if (l != ClipLength.values.first) const SizedBox(height: 8),
        _LengthOption(length: l, selected: value == l, onTap: onChanged),
      ],
      if (note != null) ...[
        const SizedBox(height: 6),
        Text(note,
            style: TextStyle(fontSize: 12, height: 1.5, color: error != null ? colors.error : colors.muted)),
      ],
    ]);
  }
}

class _LengthOption extends StatelessWidget {
  const _LengthOption({required this.length, required this.selected, required this.onTap});

  final ClipLength length;
  final bool selected;
  final ValueChanged<ClipLength>? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? colors.thumb : colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? colors.primary : colors.line, width: selected ? 2 : 1),
        ),
        // No clipBehavior: `Clip` here is the app's clip model. The ink is kept inside by customBorder.
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: onTap == null ? null : () => onTap!(length),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(lengthIcon(length), size: 22, color: selected ? colors.primary : colors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(length.choice, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: colors.ink)),
                  const SizedBox(height: 2),
                  // muted is too faint on the chosen option's tint (4.4:1 in light mode); body is not.
                  ValueListenableBuilder(
                    valueListenable: lengthBands,
                    builder: (context, bands, _) => Text(length.hint(bands),
                        style: TextStyle(fontSize: 12, height: 1.45, color: selected ? colors.body : colors.muted)),
                  ),
                ]),
              ),
              if (selected) Icon(Icons.check_circle, size: 20, color: colors.primary),
            ]),
          ),
        ),
      ),
    );
  }
}
