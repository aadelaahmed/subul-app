import 'package:material_ui/material_ui.dart';

/// A form's scrolling body that keeps every field built.
///
/// A plain ListView builds only what is near the screen. A field scrolled far away is thrown
/// away, so Form.validate() skips it and an error the server reported for it is gone when the
/// user scrolls back. Forms are short, so building all of them costs nothing.
class FormScroll extends StatelessWidget {
  const FormScroll({super.key, required this.padding, required this.children});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// After the next frame, scrolls the first field showing an error into view.
///
/// Fields are visited in tree order, which is top-to-bottom in a [FormScroll]. When no text
/// field has an error, [fallback] (a widget with its own error line, such as the length choice)
/// is shown instead, if given.
void revealFirstError(GlobalKey<FormState> form, {GlobalKey? fallback}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final root = form.currentContext;
    if (root == null || !root.mounted) return;
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is FormFieldState && (e.state as FormFieldState).hasError) {
        found = e;
        return;
      }
      e.visitChildren(visit);
    }

    (root as Element).visitChildren(visit);
    final target = found ?? fallback?.currentContext;
    if (target == null || !target.mounted) return;
    Scrollable.ensureVisible(target, alignment: 0.15, duration: const Duration(milliseconds: 250));
  });
}
