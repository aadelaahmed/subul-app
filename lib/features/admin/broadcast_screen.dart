import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/format.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';
import 'same_video_clips.dart';

/// «تنبيه للجميع» (NEXT-TASKS N18): the admin writes a short message, may point it at a clip, sees how it will look,
/// confirms, and every phone that allows notifications gets it; the app's home screen shows it for a week. Below, the
/// ones sent, with whether the phones were reached.
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});

  static const screenTitle = 'تنبيه للجميع';
  static const sendLabel = 'أرسل للجميع';
  static const confirmTitle = 'إرسال إلى كل المستخدمين؟';
  static const sent = 'أُرسل التنبيه إلى الهواتف، ويظهر في أعلى الأبواب أسبوعًا.';
  static const notPushed = 'حُفظ ويظهر في أعلى الأبواب، لكن لم يصل إلى الهواتف';

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  AdminSearchHit? _clip;
  bool _sending = false;
  Map<String, String> _serverErrors = {};
  Future<List<AdminBroadcast>>? _history;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _body]) {
      c.addListener(() => setState(() {})); // the preview follows the typing
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _history ??= AppScope.of(context).admin.broadcasts();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickClip() async {
    final hit = await showDialog<AdminSearchHit>(
      context: context,
      builder: (_) => const ClipPickerDialog(title: 'المقطع الذي يفتحه التنبيه'),
    );
    if (hit != null && mounted) setState(() => _clip = hit);
  }

  Future<void> _send() async {
    setState(() => _serverErrors = {});
    if (!(_form.currentState?.validate() ?? false)) return;
    final sure = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(BroadcastScreen.confirmTitle),
            content: const Text('يصل إلى كل من سمح بالتنبيهات، ويظهر في أعلى الأبواب أسبوعًا. لا يمكن سحبه بعد إرساله.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('أرسل')),
            ],
          ),
        ) ??
        false;
    if (!sure || !mounted) return;
    final admin = AppScope.of(context).admin;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      final b = await admin.sendBroadcast(title: _title.text.trim(), body: _body.text.trim(), clipId: _clip?.clip.id);
      messenger.showSnackBar(SnackBar(
        content: Text(b.pushed ? BroadcastScreen.sent : '${BroadcastScreen.notPushed}: ${b.pushError ?? ''}'),
      ));
      _title.clear();
      _body.clear();
      final next = admin.broadcasts();
      setState(() {
        _clip = null;
        _history = next;
      });
    } on ApiException catch (e) {
      if (e.fieldErrors.isNotEmpty) {
        setState(() => _serverErrors = e.fieldErrors);
        _form.currentState?.validate();
      }
      messenger.showSnackBar(SnackBar(
        content: Text(e.isRateLimited
            ? 'أُرسلت تنبيهات كثيرة اليوم. حاول بعد قليل حتى لا يزعج الناس.'
            : unshownFieldError(e, const {'title', 'body'}) ?? errorMessage(e)),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      body: LitBody(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            const PageHeader(
              title: BroadcastScreen.screenTitle,
              subtitle: 'رسالة قصيرة تصل إلى هواتف الجميع، مثل مقطع مهم. استعملها قليلًا.',
              back: true,
              padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
            ),
            TextFormField(
              controller: _title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'العنوان'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب عنوانًا.' : _serverError('title'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _body,
              minLines: 2,
              maxLines: 5,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'الرسالة', alignLabelWithHint: true),
              validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب الرسالة.' : _serverError('body'),
            ),
            const SizedBox(height: 8),
            if (_clip == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _pickClip,
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('يفتح مقطعًا (اختياري)'),
                ),
              )
            else
              Card(
                child: ListTile(
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text(_clip!.clip.title),
                  subtitle: Text(_clip!.published ? 'يفتحه التنبيه' : 'مخفي عن المستخدمين: أظهره أولًا',
                      style: TextStyle(color: _clip!.published ? colors.muted : colors.error)),
                  trailing: IconButton(
                    tooltip: 'بلا مقطع',
                    onPressed: () => setState(() => _clip = null),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text('كما يظهر على الهاتف', style: TextStyle(fontSize: 13.5, color: colors.muted)),
            const SizedBox(height: 6),
            _Preview(title: _title.text.trim(), body: _body.text.trim()),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                  : const Icon(Icons.campaign_outlined),
              label: const Text(BroadcastScreen.sendLabel),
            ),
            const SizedBox(height: 24),
            Text('ما أُرسل', style: const TextStyle(fontFamily: kDisplayFont, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            FutureBuilder<List<AdminBroadcast>>(
              future: _history,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const LoadingView();
                if (snap.hasError) return Text(errorMessage(snap.error!), style: TextStyle(color: colors.error));
                final sent = snap.data!;
                if (sent.isEmpty) return Text('لم يُرسل شيء بعد.', style: TextStyle(color: colors.muted));
                return Column(children: [for (final b in sent) _SentRow(b: b)]);
              },
            ),
          ]),
        ),
      ),
    );
  }

  String? _serverError(String field) => _serverErrors.containsKey(field) ? fieldMessage(field) : null;
}

/// How the notification will look on a phone: the app's name, the title and the message.
class _Preview extends StatelessWidget {
  const _Preview({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: colors.chip, borderRadius: BorderRadius.circular(18)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.local_fire_department_outlined, color: colors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('سُبُل', style: TextStyle(fontSize: 12.5, color: colors.muted)),
            Text(title.isEmpty ? 'العنوان' : title,
                style: TextStyle(fontWeight: FontWeight.w800, color: title.isEmpty ? colors.muted : colors.ink)),
            Text(body.isEmpty ? 'الرسالة' : body,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(height: 1.5, color: body.isEmpty ? colors.muted : colors.body)),
          ]),
        ),
      ]),
    );
  }
}

class _SentRow extends StatelessWidget {
  const _SentRow({required this.b});

  final AdminBroadcast b;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(b.title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(b.body, style: TextStyle(height: 1.5, color: colors.body)),
            if (b.clipTitle != null) ...[
              const SizedBox(height: 4),
              Text('يفتح: ${b.clipTitle}', style: TextStyle(fontSize: 13.5, color: colors.muted)),
            ],
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Pill(
                text: b.pushed ? 'وصل إلى الهواتف' : 'لم يصل إلى الهواتف',
                background: b.pushed ? colors.acceptedBg : colors.pendingBg,
                foreground: b.pushed ? colors.acceptedFg : colors.pendingFg,
              ),
              Text(sentLabel(b.sentAt), style: TextStyle(fontSize: 13, color: colors.muted)),
            ]),
            if (!b.pushed && b.pushError != null) ...[
              const SizedBox(height: 4),
              Text(b.pushError!, style: TextStyle(fontSize: 12.5, color: colors.muted), textDirection: TextDirection.ltr),
            ],
          ]),
        ),
      ),
    );
  }
}
