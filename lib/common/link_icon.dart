import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../models/models.dart';
import 'sites.dart';

export 'sites.dart';

/// The two link icons, whatever the site: a play mark to watch (a video link) and headphones to listen (an audio
/// link). Adel chose two plain icons over each site's logo, to keep it simple for users (7 Dec, doc 31); the site's
/// name is said in words where it helps.
IconData linkIconData(LinkKind kind) => kind == LinkKind.audio ? Icons.headphones_rounded : Icons.play_arrow_rounded;

/// [linkIconData] as a widget. Without [color] it takes the surrounding icon colour (e.g. a filled button's text
/// colour), or the theme's accent when [accent].
class LinkIcon extends StatelessWidget {
  const LinkIcon({super.key, required this.kind, this.size = 20, this.color, this.accent = false});

  final LinkKind kind;
  final double size;
  final Color? color;

  /// Use the theme's accent colour instead of the surrounding icon colour.
  final bool accent;

  @override
  Widget build(BuildContext context) =>
      Icon(linkIconData(kind), size: size, color: color ?? (accent ? context.colors.primary : null));
}

/// Small icons of what a clip offers, for clip cards: a play mark when it can be watched, headphones when it can be
/// heard, so people looking for something to listen to see it at a glance. Read out with the sites' names, e.g.
/// "فيديو على يوتيوب، صوت على ساوند كلاود".
class LinkMarks extends StatelessWidget {
  const LinkMarks({super.key, required this.links, this.size = 15});

  final List<ClipLink> links;
  final double size;

  static String describe(List<ClipLink> links) => links
      .map((l) => '${l.isAudio ? 'صوت' : 'فيديو'}${isNamedSite(l.site) ? ' على ${siteName(l.site)}' : ''}')
      .join('، ');

  @override
  Widget build(BuildContext context) => Semantics(
        label: describe(links),
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, l) in links.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            LinkIcon(kind: l.kind, size: size, color: context.colors.muted),
          ],
        ]),
      );
}

/// One link on one line: its icon (watch or listen), then the link itself (left to right, cut with … when long).
class LinkLine extends StatelessWidget {
  const LinkLine({super.key, required this.url, required this.kind, this.style, this.trailing});

  final String url;
  final LinkKind kind;
  final TextStyle? style;

  /// E.g. a button that opens the link.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        LinkIcon(kind: kind, size: 16, color: style?.color ?? context.colors.muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: style),
        ),
        ?trailing,
      ]);
}
