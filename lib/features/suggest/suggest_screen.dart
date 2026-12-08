import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/form_scroll.dart';
import '../../common/format.dart';
import '../../common/link_field.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import '../account/sign_in_view.dart';

/// Suggest a clip for a bab. Needs an account; only the admin ever sees the suggestion.
class SuggestScreen extends StatelessWidget {
  const SuggestScreen({super.key, this.initialBabId});

  final int? initialBabId;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return Scaffold(
      body: LitBody(
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => session.isSignedIn
              ? SuggestForm(initialBabId: initialBabId)
              : const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: EdgeInsetsDirectional.fromSTEB(20, 12, 20, 0), child: SquareBackButton()),
                  Expanded(child: SignInView(reason: 'سجّل الدخول لترسل اقتراحك ونتابعه معك.')),
                ]),
        ),
      ),
    );
  }
}

class SuggestForm extends StatefulWidget {
  const SuggestForm({super.key, this.initialBabId});

  final int? initialBabId;

  @override
  State<SuggestForm> createState() => _SuggestFormState();
}

class _SuggestFormState extends State<SuggestForm> {
  final _form = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _audioUrl = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _reason = TextEditingController();
  Future<List<Bab>>? _babs;
  int? _babId;
  bool _sending = false;
  Map<String, String> _serverErrors = {};

  /// The start time written in a pasted link (the video link's, else the audio link's), shown so the user knows
  /// it will be used.
  int? _linkStart;

  @override
  void initState() {
    super.initState();
    _babId = widget.initialBabId;
    for (final c in [_url, _audioUrl]) {
      c.addListener(() {
        final start = startFromLink(_url.text) ?? startFromLink(_audioUrl.text);
        if (start != _linkStart) setState(() => _linkStart = start);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _babs ??= AppScope.of(context).api.babs();
  }

  @override
  void dispose() {
    for (final c in [_url, _audioUrl, _from, _to, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The fields this form marks itself when the server rejects them.
  static const _formFields = {'url', 'audioUrl', 'babId', 'reason', 'startSec', 'endSec'};

  String? _serverError(String field) => _serverErrors.containsKey(field) ? fieldMessage(field) : null;

  Future<void> _submit() async {
    setState(() => _serverErrors = {});
    final valid = _form.currentState?.validate() ?? false;
    if (!valid) {
      revealFirstError(_form);
      return;
    }
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    try {
      await scope.api.suggest(
        url: _url.text.trim().isEmpty ? null : _url.text.trim(),
        audioUrl: _audioUrl.text.trim().isEmpty ? null : _audioUrl.text.trim(),
        babId: _babId!,
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
        startSec: parseClock(_from.text),
        endSec: parseClock(_to.text),
      );
      messenger.showSnackBar(const SnackBar(content: Text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.')));
      if (navigator.canPop()) navigator.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.fieldErrors.isNotEmpty) {
        setState(() => _serverErrors = e.fieldErrors);
        _form.currentState?.validate();
        revealFirstError(_form);
        // A field this form has no input for must not be lost.
        final unshown = unshownFieldError(e, _formFields);
        if (unshown != null) messenger.showSnackBar(SnackBar(content: Text(unshown)));
      } else {
        messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Form(
      key: _form,
      child: FormScroll(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const PageHeader(
          title: 'شاركنا مقطعًا نفعك',
          subtitle: 'رابط فيديو، أو رابطًا سمعيًا، أو الاثنين. يراجعه المشرف وحده خلال أسبوع، ولا يظهر اقتراحك لأحد غيره.',
          back: true,
          padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
        ),
        const SizedBox(height: 8),
        LinkField(
          controller: _url,
          kind: LinkKind.video,
          helper: startFromLink(_url.text) != null
              ? 'وجدنا وقت البداية في الرابط: ${clock(_linkStart!)}'
              : '${fromSites(LinkKind.video)}وقت البداية في الرابط (t=) نستخدمه تلقائيًا',
          highlightHelper: startFromLink(_url.text) != null,
          validator: (v) {
            final text = v?.trim() ?? '';
            if (text.isEmpty) return _audioUrl.text.trim().isEmpty ? needOneLink : null;
            return wrongFieldMessage(text, LinkKind.video) ?? _serverError('url');
          },
        ),
        const SizedBox(height: 14),
        LinkField(
          controller: _audioUrl,
          kind: LinkKind.audio,
          helper: startFromLink(_url.text) == null && startFromLink(_audioUrl.text) != null
              ? 'وجدنا وقت البداية في الرابط: ${clock(_linkStart!)}'
              : fromSites(LinkKind.audio),
          highlightHelper: startFromLink(_url.text) == null && startFromLink(_audioUrl.text) != null,
          validator: (v) {
            final text = v?.trim() ?? '';
            if (text.isEmpty) return _serverError('audioUrl');
            return wrongFieldMessage(text, LinkKind.audio) ?? _serverError('audioUrl');
          },
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<Bab>>(
          future: _babs,
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorView(
                  error: snap.error!,
                  onRetry: () => setState(() {
                        _babs = AppScope.of(context).api.babs(); // block body: setState must not return a Future
                      }));
            }
            final babs = snap.data ?? const <Bab>[];
            final selected = babs.any((b) => b.id == _babId) ? _babId : null;
            return DropdownButtonFormField<int>(
              key: ValueKey('babs-${babs.length}'), // rebuilt once the list arrives, so the preselected bab shows
              initialValue: selected,
              decoration: const InputDecoration(labelText: 'الباب'),
              // Fill the field's width instead of growing to the longest bab name (which overflowed small
              // phones at large text). The field shows one line; the open menu shows each name in full.
              isExpanded: true,
              itemHeight: null,
              selectedItemBuilder: (context) => [
                for (final b in babs) Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
              items: [for (final b in babs) DropdownMenuItem(value: b.id, child: Text(b.name))],
              onChanged: (v) => setState(() => _babId = v),
              validator: (v) => v == null ? 'اختر الباب.' : _serverError('babId'),
            );
          },
        ),
        const SizedBox(height: 14),
        _TimeFields(
          from: _timeField(_from, 'من (اختياري)', 'startSec', hint: _linkStart == null ? null : clock(_linkStart!)),
          to: _timeField(_to, 'إلى (اختياري)', 'endSec'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _reason,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          // The counter shares a line with the error text and squeezed long Arabic errors into a
          // narrow column at large text; show it only when the limit is actually near.
          buildCounter: (context, {required currentLength, required isFocused, maxLength}) =>
              maxLength == null || currentLength < maxLength - 100 ? null : Text('$currentLength / $maxLength'),
          decoration: const InputDecoration(
            labelText: 'لماذا يناسب هذا الباب؟ (اختياري)',
            alignLabelWithHint: true,
          ),
          validator: (_) => _serverError('reason'),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: _sending
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
              : const Text('أرسل الاقتراح'),
        ),
        const SizedBox(height: 10),
        Text('يمكنك إرسال 20 اقتراحًا في اليوم',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.muted)),
      ]),
    );
  }

  Widget _timeField(TextEditingController controller, String label, String field, {String? hint}) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.datetime,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label, hintText: hint ?? '41:05'),
        validator: (v) {
          final text = v?.trim() ?? '';
          if (text.isNotEmpty && parseClock(text) == null) return 'اكتب الوقت هكذا: 41:05';
          if (field == 'endSec' && text.isNotEmpty) {
            final from = parseClock(_from.text), to = parseClock(text);
            if (from != null && to != null && to <= from) return fieldMessage('endSec');
          }
          return _serverError(field);
        },
      );
}

/// The start and end fields side by side, or one above the other when half the width would cut
/// their labels (small phones, large text).
class _TimeFields extends StatelessWidget {
  const _TimeFields({required this.from, required this.to});

  final Widget from;
  final Widget to;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(100) / 100;
        final sideBySide = (constraints.maxWidth - 10) / 2 >= 140 * textScale;
        if (!sideBySide) return Column(children: [from, const SizedBox(height: 14), to]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: from),
          const SizedBox(width: 10),
          Expanded(child: to),
        ]);
      });
}
