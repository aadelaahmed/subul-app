import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/length_bands.dart';
import '../app/theme.dart';
import '../core/config.dart';
import '../models/models.dart';
import 'messages.dart';
import 'playlists.dart';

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

/// Subul's own picture, shown when a clip has no picture of its own (or the admin switched it off): the lamp's
/// amber light on night navy, with the word سُبُل.
class SubulPicture extends StatelessWidget {
  const SubulPicture({super.key, this.word = true});

  /// False where something sits in the middle of the picture (the clip page's play button): only the light shows.
  final bool word;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LayoutBuilder(builder: (context, size) {
          final h = size.maxHeight.isFinite ? size.maxHeight : 90.0;
          // The navy ground under the light: a BoxDecoration ignores its colour once it has a gradient.
          return ColoredBox(
            color: context.colors.thumb,
            child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                radius: 0.75,
                colors: [Color(0x80F5B841), Color(0x00F5B841)],
              ),
            ),
            child: !word
                ? const SizedBox.expand()
                : Center(
              child: Text('سُبُل',
                  textScaler: TextScaler.noScaling, // a picture, not text to read: it keeps its size
                  style: TextStyle(
                    fontFamily: kDisplayFont,
                    fontWeight: FontWeight.w800,
                    fontSize: (h * 0.26).clamp(12.0, 44.0),
                    color: const Color(0xFFF5B841),
                    height: 1.2,
                  )),
            ),
          ),
          );
        }),
      );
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
      {super.key, this.url, required this.width, required this.height, this.radius = 10, this.label, this.word = true});

  /// Whether Subul's own picture (when there is no picture) shows its word; see [SubulPicture.word].
  final bool word;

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
      borderRadius: BorderRadius.circular(radius),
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

/// The lamp's soft light at the top of a screen (Siraj). Put it first in a [Stack] behind the content.
class LampGlow extends StatelessWidget {
  const LampGlow({super.key, this.top = -150});

  final double top;

  @override
  Widget build(BuildContext context) => Positioned(
        top: top,
        left: 0,
        right: 0,
        height: 360,
        // The design's 560×360 ellipse ("closest-side"): a circle that fades out exactly at its edge, stretched
        // sideways, so the light never stops at a hard line.
        child: IgnorePointer(
          child: ClipRect(
            child: OverflowBox(
              minWidth: 560,
              maxWidth: 560,
              child: Transform.scale(
                scaleX: 560 / 360,
                child: SizedBox.square(
                  dimension: 360,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                          radius: 0.5, colors: [context.colors.halo, context.colors.halo.withValues(alpha: 0)]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The small glowing amber dot before a count («8 مقاطع»), Siraj's mark for "lit".
class GlowDot extends StatelessWidget {
  const GlowDot({super.key, this.size = 7});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.colors.accent,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: context.colors.accent, blurRadius: 8)],
        ),
      );
}

/// An icon in a rounded tile (account rows, tools), as Siraj draws them.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.size = 44});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: context.colors.chip, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: context.colors.primary),
      );
}

/// The design's 48×48 rounded-square icon buttons on the second surface (home header, back buttons).
ButtonStyle squareIconButton(BuildContext context) => IconButton.styleFrom(
      backgroundColor: context.colors.chip,
      foregroundColor: context.colors.ink,
      minimumSize: const Size(48, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );

/// Siraj's back button: a rounded square at the screen's start corner, pointing back (right, in Arabic).
class SquareBackButton extends StatelessWidget {
  const SquareBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        style: squareIconButton(context),
        onPressed: onPressed ?? () => Navigator.maybePop(context),
        icon: const Icon(Icons.chevron_left), // mirrors in RTL: points back, to the right
      );
}

/// A screen's title as Siraj sets it: big and bold at the top of the page, an optional line under it, and on a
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
              fontFamily: kDisplayFont, fontSize: 28, fontWeight: FontWeight.w800, height: 1.4, color: colors.ink)),
    );
    final top = <Widget>[
      if (showBack) const SquareBackButton(),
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

/// A screen body under the lamp's light: the halo at the top, the content below the status bar.
class LitBody extends StatelessWidget {
  const LitBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(children: [
        const LampGlow(),
        Positioned.fill(child: SafeArea(bottom: false, child: child)),
      ]);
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

/// «قائمة تشغيل» in place of the length tag, for a clip or suggestion whose link is a whole playlist (N17).
class PlaylistTag extends StatelessWidget {
  const PlaylistTag({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.playlist_play_rounded, size: 15, color: c.primary),
        const SizedBox(width: 3),
        Flexible(
          child: Text(playlistLabel,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.ink)),
        ),
      ]),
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

/// «● 8 مقاطع · بترتيب المشرف»: a glowing dot and a short line in the lamp's text colour.
class LitLine extends StatelessWidget {
  const LitLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        const GlowDot(),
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
