import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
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
          const Icon(Icons.cloud_off_outlined, size: 40, color: SubulColors.muted),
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
          Icon(icon, size: 40, color: SubulColors.muted),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: SubulColors.muted, height: 1.6)),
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
      color: SubulColors.thumb,
      alignment: Alignment.center,
      child: const Icon(Icons.play_arrow_rounded, color: SubulColors.primary, size: 30),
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
