import 'package:material_ui/material_ui.dart';

import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';

// The bab form, shared by the dashboard (new bab) and the bab view (edit). The abwab list itself
// lives in dashboard_screen.dart.

/// What the bab form returns.
class BabForm {
  const BabForm({required this.slug, required this.name, this.description, required this.sortOrder, required this.published});

  final String slug;
  final String name;
  final String? description;
  final int sortOrder;
  final bool published;
}

/// Create or edit a bab. The slug is the bab's address in links (letters, digits, dashes).
///
/// With [onSave], the dialog saves itself: it stays open while saving and, if the server refuses
/// (a slug already in use, a field too long...), shows why under the field instead of closing.
/// It closes with the form only once the save worked.
class BabFormDialog extends StatefulWidget {
  const BabFormDialog({super.key, this.initial, this.onSave});

  final AdminBab? initial;
  final Future<void> Function(BabForm form)? onSave;

  /// The server's limits (AdminBabController), so typing stops where saving would fail.
  static const maxSlug = 60, maxName = 120, maxDescription = 500;

  @override
  State<BabFormDialog> createState() => _BabFormDialogState();
}

class _BabFormDialogState extends State<BabFormDialog> {
  static final _slugPattern = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

  final _form = GlobalKey<FormState>();
  late final _slug = TextEditingController(text: widget.initial?.slug ?? '');
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _description = TextEditingController(text: widget.initial?.description ?? '');
  late final _order = TextEditingController(text: '${widget.initial?.sortOrder ?? 0}');
  late bool _published = widget.initial?.published ?? false;
  bool _saving = false;

  /// Problems the server reported, by field, and one that is not about a field.
  Map<String, String> _serverErrors = {};
  String? _error;

  static const _fieldText = {
    'slug': 'حروف إنجليزية صغيرة وأرقام وشرطات فقط، حتى 60 حرفًا.',
    'name': 'اكتب اسم الباب، حتى 120 حرفًا.',
    'description': 'الوصف أطول من المسموح (500 حرف).',
    'sortOrder': 'اكتب رقمًا.',
  };

  String? _server(String field) => _serverErrors.containsKey(field) ? _serverErrors[field] : null;

  @override
  void dispose() {
    for (final c in [_slug, _name, _description, _order]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _serverErrors = {};
      _error = null;
    });
    if (!(_form.currentState?.validate() ?? false)) return;
    final description = _description.text.trim();
    final form = BabForm(
      slug: _slug.text.trim(),
      name: _name.text.trim(),
      description: description.isEmpty ? null : description,
      sortOrder: int.parse(_order.text.trim()),
      published: _published,
    );
    final onSave = widget.onSave;
    if (onSave != null) {
      setState(() => _saving = true);
      try {
        await onSave(form);
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          if (e.isConflict) {
            _serverErrors = {'slug': 'هذا المعرّف مستخدم لباب آخر. اختر معرّفًا آخر.'};
          } else if (e.fieldErrors.isNotEmpty) {
            _serverErrors = {for (final f in e.fieldErrors.keys) f: _fieldText[f] ?? errorMessage(e)};
            final unshown = e.fieldErrors.keys.where((f) => !_fieldText.containsKey(f));
            if (unshown.isNotEmpty) _error = errorMessage(e);
          } else {
            _error = errorMessage(e);
          }
        });
        _form.currentState?.validate();
        return;
      }
    }
    if (mounted) Navigator.pop(context, form);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true, // small phone + keyboard + large text: the fields scroll, the buttons stay
      title: Text(widget.initial == null ? 'باب جديد' : 'تعديل الباب'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              maxLength: BabFormDialog.maxName,
              buildCounter: nearLimitCounter,
              decoration: const InputDecoration(labelText: 'الاسم', hintText: 'باب التوبة'),
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'اكتب اسم الباب.' : _server('name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _slug,
              maxLength: BabFormDialog.maxSlug,
              buildCounter: nearLimitCounter,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'المعرّف في الروابط', hintText: 'tawba'),
              validator: (v) => _slugPattern.hasMatch(v?.trim() ?? '')
                  ? _server('slug')
                  : 'حروف إنجليزية صغيرة وأرقام وشرطات فقط، مثل tawba أو amr-bil-maruf',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLines: 2,
              maxLength: BabFormDialog.maxDescription,
              buildCounter: nearLimitCounter,
              decoration: const InputDecoration(labelText: 'وصف قصير (اختياري)', hintText: 'حين تريد أن ترجع وتبدأ من جديد'),
              validator: (_) => _server('description'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _order,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الترتيب في الصفحة الرئيسية', helperText: 'الأصغر يظهر أولًا'),
              validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'اكتب رقمًا.' : _server('sortOrder'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('منشور'),
              subtitle: const Text('يظهر للمستخدمين في الصفحة الرئيسية'),
              value: _published,
              onChanged: (v) => setState(() => _published = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('حفظ'),
        ),
      ],
    );
  }
}
