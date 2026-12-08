import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';

/// Admin: the shows and channels clips come from (e.g. the Wa'y podcast). Users see the source's
/// name under each clip; the clip editor offers this list.
class SourcesScreen extends StatefulWidget {
  const SourcesScreen({super.key});

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  Future<List<Source>>? _sources;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sources ??= AppScope.of(context).api.sources();
  }

  void _reload() {
    final sources = AppScope.of(context).api.sources();
    setState(() {
      _sources = sources;
    });
  }

  Future<void> _edit([Source? source]) async {
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // The dialog saves itself and stays open on errors, showing them under the fields.
    final form = await showDialog<SourceForm>(
      context: context,
      builder: (_) => SourceFormDialog(
        initial: source,
        onSave: (form) async {
          if (source == null) {
            await scope.admin.createSource(
                name: form.name, url: form.url, imageUrl: form.imageUrl, description: form.description);
          } else {
            await scope.admin.updateSource(source.id,
                name: form.name, url: form.url, imageUrl: form.imageUrl, description: form.description);
          }
        },
      ),
    );
    if (form == null || !mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(source == null ? 'أُضيف المصدر' : 'حُفظ المصدر')));
    _reload();
  }

  Future<void> _delete(Source source) async {
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف ${source.name}؟'),
        content: const Text('تبقى المقاطع كما هي، لكن بدون اسم المصدر تحتها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await scope.admin.deleteSource(source.id);
      messenger.showSnackBar(const SnackBar(content: Text('حُذف المصدر')));
      _reload();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Screen width in "unscaled" pixels: with a large font the labelled button no longer fits.
    final roomy = MediaQuery.sizeOf(context).width / (MediaQuery.textScalerOf(context).scale(14) / 14);
    final header = PageHeader(
      title: 'المصادر',
      back: true,
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
      actions: [
        if (roomy >= 300)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 18)),
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('مصدر جديد'),
          )
        else
          IconButton.filled(tooltip: 'مصدر جديد', icon: const Icon(Icons.add), onPressed: () => _edit()),
      ],
    );
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 24);
    return Scaffold(
      body: LitBody(
        child: FutureBuilder<List<Source>>(
          future: _sources,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return ListView(padding: padding, children: [header, const LoadingView()]);
            }
            if (snap.hasError) {
              return ListView(padding: padding, children: [header, ErrorView(error: snap.error!, onRetry: _reload)]);
            }
            final sources = snap.data!;
            if (sources.isEmpty) {
              return ListView(padding: padding, children: [
                header,
                const EmptyView(
                    message: 'لا توجد مصادر بعد. أضف البرنامج أو القناة التي تأخذ منها المقاطع، مثل بودكاست وعي.'),
              ]);
            }
            return ListView.separated(
              padding: padding,
              itemCount: sources.length + 1,
              separatorBuilder: (context, index) => SizedBox(height: index == 0 ? 0 : 12),
              itemBuilder: (context, i) {
                if (i == 0) return header;
                final s = sources[i - 1];
                final about = [s.description, s.url].whereType<String>().where((t) => t.isNotEmpty);
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(kCardRadius),
                    onTap: () => _edit(s),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 14, 14),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.name,
                                style: TextStyle(
                                    fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w800, height: 1.5, color: colors.ink)),
                            for (final t in about)
                              Text(t,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, height: 1.6, color: colors.muted)),
                          ]),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          tooltip: 'حذف ${s.name}',
                          style: squareIconButton(context),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(s),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// What the source form returns.
class SourceForm {
  const SourceForm({required this.name, this.url, this.imageUrl, this.description});

  final String name;
  final String? url;
  final String? imageUrl;
  final String? description;
}

/// Create or edit a source. With [onSave] it saves itself and stays open when the server refuses.
class SourceFormDialog extends StatefulWidget {
  const SourceFormDialog({super.key, this.initial, this.onSave});

  final Source? initial;
  final Future<void> Function(SourceForm form)? onSave;

  /// The server's limits (SourceController).
  static const maxName = 120, maxLink = 500, maxDescription = 500;

  @override
  State<SourceFormDialog> createState() => _SourceFormDialogState();
}

class _SourceFormDialogState extends State<SourceFormDialog> {
  static final _link = RegExp(r'^https?://\S+$');

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _url = TextEditingController(text: widget.initial?.url ?? '');
  late final _image = TextEditingController(text: widget.initial?.imageUrl ?? '');
  late final _description = TextEditingController(text: widget.initial?.description ?? '');
  bool _saving = false;
  Map<String, String> _serverErrors = {};
  String? _error;

  static const _fieldText = {
    'name': 'اكتب اسم المصدر، حتى 120 حرفًا.',
    'url': 'اكتب رابطًا يبدأ بـ https://، حتى 500 حرف.',
    'imageUrl': 'اكتب رابطًا يبدأ بـ https://، حتى 500 حرف.',
    'description': 'الوصف أطول من المسموح (500 حرف).',
  };

  String? _server(String field) => _serverErrors[field];

  @override
  void dispose() {
    for (final c in [_name, _url, _image, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  String? _linkCheck(String? v) {
    final text = v?.trim() ?? '';
    return text.isEmpty || _link.hasMatch(text) ? null : 'اكتب رابطًا يبدأ بـ https://';
  }

  Future<void> _save() async {
    setState(() {
      _serverErrors = {};
      _error = null;
    });
    if (!(_form.currentState?.validate() ?? false)) return;
    final form =
        SourceForm(name: _name.text.trim(), url: _orNull(_url), imageUrl: _orNull(_image), description: _orNull(_description));
    final onSave = widget.onSave;
    if (onSave != null) {
      setState(() => _saving = true);
      try {
        await onSave(form);
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _serverErrors = {
            for (final f in e.fieldErrors.keys)
              if (_fieldText.containsKey(f)) f: _fieldText[f]!,
          };
          if (_serverErrors.length < e.fieldErrors.length || e.fieldErrors.isEmpty) _error = errorMessage(e);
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
      title: Text(widget.initial == null ? 'مصدر جديد' : 'تعديل المصدر'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              maxLength: SourceFormDialog.maxName,
              buildCounter: nearLimitCounter,
              decoration: const InputDecoration(labelText: 'الاسم', hintText: 'بودكاست وعي'),
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'اكتب اسم المصدر.' : _server('name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _url,
              maxLength: SourceFormDialog.maxLink,
              buildCounter: nearLimitCounter,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رابط القناة أو البرنامج (اختياري)', hintText: 'https://www.youtube.com/@…', hintTextDirection: TextDirection.ltr),
              validator: (v) => _linkCheck(v) ?? _server('url'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _image,
              maxLength: SourceFormDialog.maxLink,
              buildCounter: nearLimitCounter,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رابط الشعار (اختياري)', hintText: 'https://…', hintTextDirection: TextDirection.ltr),
              validator: (v) => _linkCheck(v) ?? _server('imageUrl'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLines: 2,
              maxLength: SourceFormDialog.maxDescription,
              buildCounter: nearLimitCounter,
              decoration: const InputDecoration(labelText: 'وصف قصير (اختياري)'),
              validator: (_) => _server('description'),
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
