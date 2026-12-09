import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../models/models.dart';
import 'link_icon.dart';

/// Shown when a form has neither link: a clip needs at least one.
const needOneLink = 'ضع رابط الفيديو أو الرابط السمعي، أو الاثنين.';

/// The field's label: «رابط الفيديو» or «الرابط السمعي».
String linkLabel(LinkKind kind) => kind == LinkKind.video ? 'رابط الفيديو' : 'الرابط السمعي';

/// A video-link or audio-link field. Its start shows the field's icon (a play mark to watch, headphones to listen), the
/// same icons as the clip's buttons. Under it, as the link is typed (N17): the site found («✓ يوتيوب»), or for a site we
/// don't take, the ones we do; then [helper]. No list of sites while it is empty.
class LinkField extends StatelessWidget {
  const LinkField({
    super.key,
    required this.controller,
    required this.kind,
    this.helper,
    this.highlightHelper = false,
    this.validator,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final LinkKind kind;
  final String? helper;

  /// The helper says something found in the link (e.g. its start time): shown in the accent colour.
  final bool highlightHelper;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: controller,
    builder: (context, value, _) => _field(context, value.text),
  );

  Widget _field(BuildContext context, String text) {
    final refused = siteRefusedMessage(text, kind);
    final found = refused == null ? siteFound(text, kind) : null;
    final extra = helper == null || helper!.trim().isEmpty ? null : helper!.trim();
    final line = refused ?? [?found, ?extra].join(' · ');
    final colors = context.colors;
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.url,
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        labelText: linkLabel(kind),
        hintText: kind == LinkKind.video ? 'https://youtu.be/…' : 'https://soundcloud.com/…',
        // A link reads left to right, its hint too (in the RTL default, "https://youtu.be/…" came out reversed).
        hintTextDirection: TextDirection.ltr,
        helperText: line.isEmpty ? null : line,
        helperMaxLines: 3,
        helperStyle: refused != null
            ? TextStyle(color: colors.error, fontWeight: FontWeight.w600)
            : highlightHelper || found != null
            ? TextStyle(color: colors.primary, fontWeight: FontWeight.w600)
            : null,
        prefixIcon: ExcludeSemantics(child: LinkIcon(kind: kind, accent: true)),
      ),
      validator: (v) => validator?.call(v) ?? siteRefusedMessage(v ?? '', kind),
      onFieldSubmitted: onSubmitted,
    );
  }
}
