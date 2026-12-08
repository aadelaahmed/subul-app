import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/length_bands.dart';
import '../app/theme.dart';
import '../core/config.dart';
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

  /// Times like "41:05 – 48:15" read left to right.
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

/// Subul's own picture, shown when a clip has no picture of its own (or the admin switched it off) (Riwaq): deep
/// lapis, the lantern's amber star above the word سُبُل, and a turquoise line under it.
class SubulPicture extends StatelessWidget {
  const SubulPicture({super.key, this.word = true});

  /// False where something sits in the middle of the picture (the clip page's play button): only the star shows.
  final bool word;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(builder: (context, size) {
          final h = size.maxHeight.isFinite ? size.maxHeight : 90.0;
          final colors = context.colors;
          return ColoredBox(
            color: colors.thumb,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                StarMark(size: (h * 0.16).clamp(8.0, 30.0), color: colors.lamp, hole: colors.thumb),
                if (word) ...[
                  SizedBox(height: h * 0.04),
                  Text('سُبُل',
                      textScaler: TextScaler.noScaling, // a picture, not text to read: it keeps its size
                      style: TextStyle(
                        fontFamily: kDisplayFont,
                        fontWeight: FontWeight.w700,
                        fontSize: (h * 0.24).clamp(11.0, 40.0),
                        color: const Color(0xFFF3EFE4),
                        height: 1.2,
                      )),
                  SizedBox(height: h * 0.03),
                  Container(width: (h * 0.5).clamp(16.0, 90.0), height: (h * 0.018).clamp(1.0, 3.0), color: colors.tile),
                ],
              ]),
            ),
          );
        }),
      );
}

/// Riwaq's eight-point star (two squares, one turned): in each arch's crown, beside the wordmark, in the tile band.
/// [hole] draws the small round middle in that colour.
class StarMark extends StatelessWidget {
  const StarMark({super.key, this.size = 22, this.color, this.hole});

  final double size;
  final Color? color;
  final Color? hole;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: _StarPainter(color ?? context.colors.star, hole),
        ),
      );
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.color, this.hole);

  final Color color;
  final Color? hole;

  @override
  void paint(Canvas canvas, Size size) {
    paintStar(canvas, size.center(Offset.zero), size.width / 2, Paint()..color = color);
    if (hole != null) canvas.drawCircle(size.center(Offset.zero), size.width * 0.13, Paint()..color = hole!);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color || old.hole != hole;
}

/// Draws the eight-point star centred on [c], reaching [r] at its points.
void paintStar(Canvas canvas, Offset c, double r, Paint paint) {
  final side = r * 1.414 * 0.84; // a square whose corners touch the star's points, a little in
  final square = Rect.fromCenter(center: c, width: side, height: side);
  canvas.drawRect(square, paint);
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(0.785398); // 45°
  canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: side, height: side), paint);
  canvas.restore();
}

/// The band of star tiles across the top of every screen (Riwaq): turquoise stars with an amber middle on lapis, a
/// small star at each tile's corners. [height] includes the status bar it sits under.
class TileBand extends StatelessWidget {
  const TileBand({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(painter: _TilePainter(context.colors)),
        ),
      );
}

class _TilePainter extends CustomPainter {
  _TilePainter(this.colors);

  final SubulPalette colors;
  static const tile = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.tileGround);
    final star = Paint()..color = colors.tile;
    final middle = Paint()..color = colors.lamp;
    // One row of tiles on the band's bottom edge. Above it (behind the phone's status bar) the ground stays plain,
    // so the clock and the status icons are not drawn over the stars.
    final y = size.height - tile;
    for (double x = 0; x < size.width + tile; x += tile) {
      final c = Offset(x + tile / 2, y + tile / 2);
      paintStar(canvas, c, tile * 0.36, star);
      canvas.drawCircle(c, tile * 0.1, middle);
      canvas.drawCircle(Offset(x, y), tile * 0.09, star);
    }
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.colors != colors;
}

/// A picture's address to load. The server gives pictures it keeps itself as paths (doc 38):
/// `/api/v1/clips/12/picture?v=…` (a clip's own) and `/api/v1/videos/3/picture?v=…` (a TikTok, Instagram or Facebook
/// link's); the API's address goes in front. A full address (YouTube's, SoundCloud's) is used as it is.
String pictureAddress(BuildContext context, String url) {
  if (!url.startsWith('/')) return url;
  final scope = AppScope.maybeOf(context);
  if (scope != null) return scope.api.serverUrl(url).toString();
  final base = AppConfig.apiBaseUrl.toString();
  return '${base.endsWith('/') ? base.substring(0, base.length - 1) : base}$url';
}

/// The clip's picture (from its link), or Subul's own picture.
class VideoThumb extends StatelessWidget {
  const VideoThumb(
      {super.key,
      this.url,
      required this.width,
      required this.height,
      this.radius = 10,
      this.label,
      this.word = true,
      this.arch = false});

  /// Whether Subul's own picture (when there is no picture) shows its word; see [SubulPicture.word].
  final bool word;

  /// Riwaq: the picture's top is an arch, its foot keeps [radius].
  final bool arch;

  final String? url;
  final double width;
  final double height;
  final double radius;

  /// Shown at the corner, e.g. the clip's length.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final placeholder = SubulPicture(word: word);
    return ClipRRect(
      borderRadius: arch ? archRadius(width, height, foot: radius) : BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(fit: StackFit.expand, children: [
          // Subul's picture is always underneath: it shows while the link's picture loads, and if it never does.
          placeholder,
          if (url != null)
            Image.network(pictureAddress(context, url!),
                fit: BoxFit.cover, errorBuilder: (context, error, stack) => const SizedBox.shrink()),
          if (label != null)
            PositionedDirectional(
              bottom: 6,
              end: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(6)),
                child: Text(label!,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// An arch's corners for a box of [width] × [height] (Riwaq): the top is a round arch (half the width across, at most
/// [rise] high), the foot is rounded by [foot].
BorderRadius archRadius(double width, double height, {double foot = 14, double? rise}) {
  final top = Radius.elliptical(width / 2, (rise ?? width / 2).clamp(0.0, height * 0.6));
  return BorderRadius.only(
      topLeft: top, topRight: top, bottomLeft: Radius.circular(foot), bottomRight: Radius.circular(foot));
}

/// The small star before a count («8 مقاطع»), in the crown star's colour.
class StarDot extends StatelessWidget {
  const StarDot({super.key, this.size = 11});

  final double size;

  @override
  Widget build(BuildContext context) => StarMark(size: size, color: context.colors.star);
}

/// An icon in a small arch (account rows, tools), as Riwaq draws them.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.size = 44});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size + 4,
        decoration: BoxDecoration(
          color: context.colors.chip,
          borderRadius: BorderRadius.vertical(top: Radius.circular(size / 2), bottom: const Radius.circular(10)),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: context.colors.primary),
      );
}

/// The design's 48×48 icon buttons (home header, back buttons): small outlined arches on the card colour.
ButtonStyle archIconButton(BuildContext context) => IconButton.styleFrom(
      backgroundColor: context.colors.card,
      foregroundColor: context.colors.ink,
      minimumSize: const Size(48, 48),
      shape: RoundedRectangleBorder(
          side: BorderSide(color: context.colors.line),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24), bottom: Radius.circular(12))),
    );

/// The back button: a small arch at the screen's start corner, pointing back (right, in Arabic).
class ArchBackButton extends StatelessWidget {
  const ArchBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        style: archIconButton(context),
        onPressed: onPressed ?? () => Navigator.maybePop(context),
        icon: const Icon(Icons.chevron_left), // mirrors in RTL: points back, to the right
      );
}

/// A screen's title as Riwaq sets it (El Messiri): big and bold at the top of the page, an optional line under it, and on a
/// pushed screen the square back button: above the title ([inline] false, forms) or beside it ([inline] true).
/// [actions] sit at the other end of the back button's row.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.back,
    this.inline = false,
    this.actions = const [],
    this.footer,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 16),
  });

  final String title;
  final String? subtitle;

  /// Under the title and subtitle, e.g. the lit count line «8 مقاطع · منشور».
  final Widget? footer;

  /// Whether to show the back button; null: when there is a screen to go back to.
  final bool? back;
  final bool inline;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final showBack = back ?? (ModalRoute.of(context)?.canPop ?? false);
    final heading = Semantics(
      header: true,
      child: Text(title,
          style: TextStyle(
              fontFamily: kDisplayFont, fontSize: 30, fontWeight: FontWeight.w700, height: 1.35, color: colors.ink)),
    );
    final top = <Widget>[
      if (showBack) const ArchBackButton(),
      if (inline) ...[
        if (showBack) const SizedBox(width: 12),
        Expanded(child: heading),
      ] else
        const Spacer(),
      for (final a in actions) ...[const SizedBox(width: 8), a],
    ];
    return Padding(
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (inline)
          Row(children: top)
        else ...[
          if (showBack || actions.isNotEmpty) ...[Row(children: top), const SizedBox(height: 10)],
          heading,
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: TextStyle(fontSize: 16, height: 1.6, color: colors.muted)),
        ],
        if (footer != null) ...[const SizedBox(height: 6), footer!],
      ]),
    );
  }
}

/// A screen body under Riwaq's band of star tiles: the band fills the status bar and runs 22 px below it (light status
/// icons on its lapis), the content starts under it.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child});

  /// The band's height under the status bar.
  static const band = 22.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Column(children: [
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: TileBand(height: top + band),
      ),
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: SafeArea(top: false, bottom: false, child: child),
        ),
      ),
    ]);
  }
}

/// Rows grouped in one card with a line between them (حسابي, التذكيرات).
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 16)});

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: context.colors.line),
              children[i],
            ],
          ]),
        ),
      );
}

/// A row of a [GroupCard]: an icon tile (with a count on it when [badge] > 0), a bold title, a line under it and,
/// when it opens something, a chevron.
class GroupRow extends StatelessWidget {
  const GroupRow({super.key, required this.icon, required this.title, this.subtitle, this.onTap, this.badge = 0});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Badge.count(count: badge, isLabelVisible: badge > 0, child: IconTile(icon: icon)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: colors.ink, height: 1.4)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: TextStyle(fontSize: 14, color: colors.muted, height: 1.5)),
              ],
            ]),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: colors.muted),
          ],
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
    ClipLength.short => (c.acceptedBg, c.acceptedFg),
    ClipLength.medium => (c.pendingBg, c.pendingFg),
    ClipLength.long => (c.expiredBg, c.ink),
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
        color: selected ? colors.chip : colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? colors.accent : colors.line, width: selected ? 2 : 1),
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

/// «✦ 8 مقاطع · بترتيب المشرف»: a small star and a short line in the accent colour.
class CountLine extends StatelessWidget {
  const CountLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        const StarDot(),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.colors.primary)),
        ),
      ]);
}

/// «استخدم صورة الفيديو»: the switch and the two pictures side by side, Subul's and the link's; the one users will
/// see is outlined. A link without a picture leaves only Subul's.
class PictureChoice extends StatelessWidget {
  const PictureChoice({super.key, required this.picture, required this.use, required this.onChanged});

  /// The link's picture, if it has one.
  final String? picture;
  final bool use;
  final ValueChanged<bool>? onChanged;

  static const label = 'استخدم صورة الفيديو';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shown = use && picture != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: colors.ink)),
        subtitle: Text(
            picture == null
                ? 'لا صورة لهذا الرابط، فتظهر صورة سُبُل.'
                : (use ? 'يرى المستخدمون صورة الفيديو.' : 'يرى المستخدمون صورة سُبُل.'),
            style: TextStyle(color: colors.muted, height: 1.5)),
        value: use,
        onChanged: onChanged,
      ),
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _PictureOption(
            label: 'صورة سُبُل',
            selected: !shown,
            onTap: onChanged == null ? null : () => onChanged!(false),
            child: const SubulPicture(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PictureOption(
            label: 'صورة الفيديو',
            selected: shown,
            onTap: onChanged == null || picture == null ? null : () => onChanged!(true),
            child: picture == null
                ? Container(
                    color: colors.chip,
                    alignment: Alignment.center,
                    child: Icon(Icons.hide_image_outlined, color: colors.muted),
                  )
                : Image.network(pictureAddress(context, picture!),
                    fit: BoxFit.cover, errorBuilder: (_, _, _) => const SubulPicture()),
          ),
        ),
      ]),
      const SizedBox(height: 14),
    ]);
  }
}

/// «صورة من عندك» (doc 38): the picture an admin gives one clip, for a link whose site gives none (TikTok,
/// Instagram, Facebook, when the server could not fetch it) or whose picture does not suit the clip. Users see it before
/// any other. [saved] is the clip's picture now (a path on the server), [picked] one chosen and not sent yet.
class OwnPictureField extends StatelessWidget {
  const OwnPictureField({super.key, this.saved, this.picked, required this.onPick, required this.onRemove});

  final String? saved;
  final Uint8List? picked;
  final VoidCallback? onPick;
  final VoidCallback? onRemove;

  static const title = 'صورة من عندك';
  static const pickLabel = 'اختر صورة';
  static const changeLabel = 'غيّر الصورة';
  static const removeLabel = 'احذف الصورة';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final has = picked != null || saved != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: colors.ink)),
      const SizedBox(height: 2),
      Text(
          has
              ? 'يراها المستخدمون بدل صورة الفيديو وصورة سُبُل.'
              : 'لمقطع لم تصل صورته (تيك توك وإنستغرام وفيسبوك أحيانًا) أو لا تناسبه صورته: لقطة شاشة من الفيديو مثلًا.',
          style: TextStyle(color: colors.muted, height: 1.5)),
      if (has) ...[
        const SizedBox(height: 10),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: picked != null
                    ? Image.memory(picked!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SubulPicture())
                    : Image.network(pictureAddress(context, saved!),
                        fit: BoxFit.cover, errorBuilder: (_, _, _) => const SubulPicture()),
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 10),
      ButtonRow(children: [
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(has ? changeLabel : pickLabel),
        ),
        if (has)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: colors.error, minimumSize: const Size(0, 48)),
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline),
            label: const Text(removeLabel),
          ),
      ]),
      const SizedBox(height: 14),
    ]);
  }
}

class _PictureOption extends StatelessWidget {
  const _PictureOption({required this.label, required this.selected, required this.onTap, required this.child});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.pendingBg : colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: selected ? colors.primary : colors.field, width: selected ? 2.5 : 2),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(aspectRatio: 16 / 9, child: child),
              ),
              const SizedBox(height: 8),
              Row(children: [
                if (selected) ...[Icon(Icons.check_circle_outline, size: 18, color: colors.primary), const SizedBox(width: 6)],
                Flexible(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700, color: selected ? colors.primary : colors.ink)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// An arch's outline for any box (Riwaq): the top is a round arch (half the box's width across, [rise] high), the foot
/// is rounded by [foot]. A shape, so cards, ink and decorations follow the size they get.
class ArchBorder extends OutlinedBorder {
  const ArchBorder({super.side, this.rise = 74, this.foot = 18});

  final double rise;
  final double foot;

  RRect _rrect(Rect rect) {
    final top = Radius.elliptical(rect.width / 2, rise.clamp(0.0, rect.height * 0.6));
    return RRect.fromRectAndCorners(rect,
        topLeft: top, topRight: top, bottomLeft: Radius.circular(foot), bottomRight: Radius.circular(foot));
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect).deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawRRect(_rrect(rect).deflate(side.width / 2), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) => ArchBorder(side: side.scale(t), rise: rise * t, foot: foot * t);

  @override
  ArchBorder copyWith({BorderSide? side}) => ArchBorder(side: side ?? this.side, rise: rise, foot: foot);
}

/// A card shaped as an arch with a second line just inside it, like a mihrab's frame (Riwaq): the home's abwab, the
/// bab page's gate. [onTap] makes the whole arch a button.
class ArchCard extends StatelessWidget {
  const ArchCard({
    super.key,
    required this.child,
    this.onTap,
    this.rise = 74,
    this.padding = const EdgeInsets.fromLTRB(12, 22, 12, 14),
  });

  final Widget child;
  final VoidCallback? onTap;
  final double rise;
  final EdgeInsetsGeometry padding;

  static const _inset = 5.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final outer = ArchBorder(side: BorderSide(color: colors.field, width: 1.5), rise: rise);
    return Material(
      color: colors.card,
      shape: outer,
      child: InkWell(
        customBorder: outer,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(_inset),
          decoration: ShapeDecoration(
              shape: ArchBorder(side: BorderSide(color: colors.line), rise: rise - _inset, foot: 13)),
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Asks before deleting (doc 39): [title], [body] (what goes, and that it cannot be undone), «إلغاء» and a red
/// «حذف». True only when the admin confirmed.
Future<bool> confirmDelete(BuildContext context, {required String title, required String body}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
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
    ) ??
    false;

/// What deleting abwab takes with it, from the server's dry run: the clips only in them (doc 39).
String deleteBabsBody(DeleteResult going) {
  final clips = going.clips == 0
      ? 'لا مقاطع تُحذف معه: مقاطعه كلها في أبواب أخرى أيضًا وتبقى فيها.'
      : going.clips == 1
          ? 'يُحذف معه مقطع واحد ليس في باب آخر.'
          : 'يُحذف معه ${going.clips} مقاطع ليست في أبواب أخرى.';
  return '$clips لا يمكن التراجع. الاقتراحات التي أُرسلت له تبقى باسمه. إن أردت إيقافه مؤقتًا فأخفِه بدل حذفه.';
}

/// Choosing several items to delete together (doc 39): «تحديد» to start; while choosing, how many are ticked,
/// «تحديد الكل», «إلغاء» and a red «حذف المحدّد». [chosen] null: not choosing.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.chosen,
    required this.total,
    required this.what,
    required this.onStart,
    required this.onAll,
    required this.onCancel,
    required this.onDelete,
  });

  final int? chosen;
  final int total;

  /// What is chosen, for the start button: «المقاطع», «الأبواب».
  final String what;
  final VoidCallback onStart;
  final VoidCallback onAll;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  static const startLabel = 'تحديد للحذف';
  static const deleteLabel = 'حذف المحدّد';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final n = chosen;
    if (n == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: total == 0 ? null : onStart,
          icon: const Icon(Icons.checklist),
          label: Text('$startLabel ($what)'),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: BoxDecoration(
        color: colors.chip,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Semantics(
          liveRegion: true,
          child: Text(n == 0 ? 'اختر ما تحذفه' : 'حُدّد $n',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.ink)),
        ),
        TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: n == total ? null : onAll,
            child: const Text('تحديد الكل')),
        TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: onCancel, child: const Text('إلغاء')),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: colors.danger, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
          onPressed: n == 0 ? null : onDelete,
          icon: const Icon(Icons.delete_outline),
          label: const Text(deleteLabel),
        ),
      ]),
    );
  }
}
