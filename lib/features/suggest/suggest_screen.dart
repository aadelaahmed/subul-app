import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/form_scroll.dart';
import '../../common/format.dart';
import '../../common/link_field.dart';
import '../../common/playlists.dart';
import '../../common/messages.dart';
import '../../common/link_icon.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import '../account/sign_in_view.dart';

/// Suggest a clip for a bab. Needs an account; only the admin ever sees the suggestion. With [editing], the user
/// changes a suggestion still waiting for review instead (doc 39).
class SuggestScreen extends StatelessWidget {
  const SuggestScreen({super.key, this.initialBabId, this.editing});

  final int? initialBabId;
  final MySubmission? editing;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return Scaffold(
      body: LitBody(
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) => session.isSignedIn
              ? SuggestForm(initialBabId: initialBabId, editing: editing)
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
  const SuggestForm({super.key, this.initialBabId, this.editing});

  final int? initialBabId;

  /// The suggestion being changed; null for a new one.
  final MySubmission? editing;

  static const editSaved = 'حُفظ تعديلك. يراجعه المشرف كما هو الآن.';
  static const editTooLate = 'راجع المشرف اقتراحك قبل أن يُحفظ تعديلك، فلم يعد تعديله ممكنًا.';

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
  final _title = TextEditingController();
  Future<List<Bab>>? _babs;
  int? _babId;
  bool _sending = false;
  Map<String, String> _serverErrors = {};

  /// The start time written in a pasted link (the video link's, else the audio link's), shown so the user knows
  /// it will be used.
  int? _linkStart;

  /// The main link is a whole playlist (N17): no times to give.
  bool _playlist = false;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _babId = editing != null ? editing.babId : widget.initialBabId;
    if (editing != null) {
      _url.text = editing.url ?? '';
      _audioUrl.text = editing.audioUrl ?? '';
      _from.text = editing.startSec == null ? '' : clock(editing.startSec!);
      _to.text = editing.endSec == null ? '' : clock(editing.endSec!);
      _reason.text = editing.reason ?? '';
      _title.text = editing.title ?? '';
    }
    // The links filled in above may carry a start (t=): read it now, as the listeners below only hear later changes
    // (doc 40: editing such a suggestion broke the form).
    _linkStart = startFromLink(_url.text) ?? startFromLink(_audioUrl.text);
    _playlist = mainIsPlaylist(_url.text, _audioUrl.text);
    for (final c in [_url, _audioUrl]) {
      c.addListener(() {
        final start = startFromLink(_url.text) ?? startFromLink(_audioUrl.text);
        if (start != _linkStart) setState(() => _linkStart = start);
        final playlist = mainIsPlaylist(_url.text, _audioUrl.text);
        if (playlist != _playlist) setState(() => _playlist = playlist);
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
    for (final c in [_url, _audioUrl, _from, _to, _reason, _title]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The fields this form marks itself when the server rejects them.
  static const _formFields = {'url', 'audioUrl', 'babId', 'reason', 'startSec', 'endSec', 'title'};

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
    final url = _url.text.trim().isEmpty ? null : _url.text.trim();
    final audioUrl = _audioUrl.text.trim().isEmpty ? null : _audioUrl.text.trim();
    final reason = _reason.text.trim().isEmpty ? null : _reason.text.trim();
    final title = _title.text.trim().isEmpty ? null : _title.text.trim();
    final editing = widget.editing;
    try {
      if (editing == null) {
        await scope.api.suggest(
          url: url,
          audioUrl: audioUrl,
          babId: _babId!,
          reason: reason,
          startSec: _playlist ? null : parseClock(_from.text),
          endSec: _playlist ? null : parseClock(_to.text),
          title: title,
        );
        messenger.showSnackBar(const SnackBar(content: Text('وصل اقتراحك. يراجعه المشرف خلال أسبوع.')));
      } else {
        await scope.api.editSuggestion(
          editing.id,
          url: url,
          audioUrl: audioUrl,
          babId: _babId!,
          reason: reason,
          startSec: _playlist ? null : parseClock(_from.text),
          endSec: _playlist ? null : parseClock(_to.text),
          title: title,
        );
        messenger.showSnackBar(const SnackBar(content: Text(SuggestForm.editSaved)));
      }
      if (navigator.canPop()) navigator.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (editing != null && e.isConflict) {
        messenger.showSnackBar(const SnackBar(content: Text(SuggestForm.editTooLate)));
      } else if (e.fieldErrors.isNotEmpty) {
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
        widget.editing == null
            ? const PageHeader(
                title: 'شاركنا مقطعًا نفعك',
                subtitle: 'رابط فيديو، أو رابطًا سمعيًا، أو الاثنين. يراجعه المشرف وحده خلال أسبوع، ولا يظهر اقتراحك لأحد غيره.',
                back: true,
                padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
              )
            : const PageHeader(
                title: 'عدّل اقتراحك',
                subtitle: 'ما دام ينتظر المراجعة. يراه المشرف كما تحفظه الآن.',
                back: true,
                padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
              ),
        const SizedBox(height: 8),
        LinkField(
          controller: _url,
          kind: LinkKind.video,
          helper: startFromLink(_url.text) != null
              ? 'وجدنا وقت البداية في الرابط: ${clock(_linkStart!)}'
              : 'وقت البداية في الرابط (t=) نستخدمه تلقائيًا',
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
              : null,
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
        // The clip's title as the user would call it (N17); the admin starts from it and can change it.
        TextFormField(
          controller: _title,
          maxLength: 200,
          buildCounter: (context, {required currentLength, required isFocused, maxLength}) =>
              maxLength == null || currentLength < maxLength - 20 ? null : Text('$currentLength / $maxLength'),
          decoration: const InputDecoration(labelText: 'عنوان المقطع (اختياري)'),
          validator: (_) => _serverError('title'),
        ),
        const SizedBox(height: 14),
        if (_playlist)
          Text('قائمة تشغيل كاملة: لا أوقات لها.', style: TextStyle(fontSize: 13.5, color: colors.muted))
        else
          _TimeFields(
            // «من» shows 00:00 (or the start found in the link); «إلى» shows nothing (Adel, doc 39).
            from: _timeField(_from, 'من (اختياري)', 'startSec', hint: _linkStart == null ? '00:00' : clock(_linkStart!)),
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
              : Text(widget.editing == null ? 'أرسل الاقتراح' : 'احفظ التعديل'),
        ),
        if (widget.editing == null) ...[
          const SizedBox(height: 10),
          Text('يمكنك إرسال 20 اقتراحًا في اليوم',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.muted)),
        ],
      ]),
    );
  }

  Widget _timeField(TextEditingController controller, String label, String field, {String? hint}) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.datetime,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label, hintText: hint),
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
