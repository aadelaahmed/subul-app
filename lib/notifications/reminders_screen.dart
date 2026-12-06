import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../models/models.dart';
import 'reminder_config.dart';

/// "التذكيرات": turn each reminder on or off and choose its time.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  @override
  void initState() {
    super.initState();
    // Notifications may have been switched off in the phone's settings since we asked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).reminders?.checkPermission();
    });
  }

  @override
  Widget build(BuildContext context) {
    final reminders = AppScope.of(context).reminders;
    return Scaffold(
      appBar: AppBar(title: const Text('التذكيرات', style: TextStyle(fontWeight: FontWeight.w700))),
      body: reminders == null || !reminders.supported
          ? const EmptyView(message: 'التذكيرات متاحة في تطبيق الهاتف.')
          : ListenableBuilder(
              listenable: reminders,
              builder: (context, _) {
                final config = reminders.config;
                return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
                  if (reminders.blocked) ...[
                    const _Blocked(),
                    const SizedBox(height: 12),
                  ],
                  if (config.daily.enabled)
                    _ReminderCard(
                      title: 'مقطع اليوم',
                      subtitle: dailyPlanText(config),
                      spec: config.daily,
                      on: reminders.dailyOn,
                      time: reminders.dailyTime,
                      onChanged: reminders.setDailyOn,
                      onTime: reminders.setDailyTime,
                    ),
                  if (config.daily.enabled && config.suggest.enabled) const SizedBox(height: 12),
                  if (config.suggest.enabled)
                    _ReminderCard(
                      title: 'اقتراح مقطع',
                      subtitle: config.suggest.body,
                      spec: config.suggest,
                      on: reminders.suggestOn,
                      time: reminders.suggestTime,
                      onChanged: reminders.setSuggestOn,
                      onTime: reminders.setSuggestTime,
                    ),
                  if (!config.anyEnabled) const EmptyView(message: 'لا توجد تذكيرات الآن.'),
                ]);
              },
            ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.title,
    required this.subtitle,
    required this.spec,
    required this.on,
    required this.time,
    required this.onChanged,
    required this.onTime,
  });

  final String title;
  final String subtitle;
  final ReminderSpec spec;
  final bool on;
  final (int, int) time;
  final Future<void> Function(bool on) onChanged;
  final Future<void> Function(int hour, int minute) onTime;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: time.$1, minute: time.$2),
      helpText: 'وقت التذكير',
    );
    if (picked != null) await onTime(picked.hour, picked.minute);
  }

  @override
  Widget build(BuildContext context) {
    final when = '${weekdaysLabel(spec.days)} · ${timeOfDayLabel(time.$1, time.$2)}';
    return Card(
      child: Column(children: [
        SwitchListTile(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle, style: TextStyle(color: context.colors.muted, height: 1.5)),
          value: on,
          onChanged: onChanged,
        ),
        if (on)
          ListTile(
            leading: Icon(Icons.schedule, color: context.colors.primary),
            title: Text(when),
            trailing: const Icon(Icons.edit_outlined, size: 20),
            onTap: () => _pickTime(context),
          ),
      ]),
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.colors.pendingBg, borderRadius: BorderRadius.circular(12)),
        child: Text(
          'الإشعارات مقفلة لسُبُل على هذا الهاتف، فلن تصلك التذكيرات. '
          'افتحها من إعدادات الهاتف ← التطبيقات ← سُبُل ← الإشعارات.',
          style: TextStyle(color: context.colors.pendingFg, height: 1.6),
        ),
      );
}

/// What the daily reminder brings over the week, e.g. "مقطع متوسط يوم الثلاثاء، ومقطع طويل يوم الجمعة،
/// ومقطع قصير في باقي الأيام". Without a plan (an older server), the reminder's own text.
String dailyPlanText(ReminderConfig c) {
  final lengths = c.dailyLengths;
  if (!lengths.enabled) return c.daily.body;
  final days = c.daily.days;
  String when(List<int> d) =>
      d.length == 7 ? 'كل يوم' : (d.length == 1 ? 'يوم ${weekdaysLabel(d)}' : 'أيام ${weekdaysLabel(d)}');
  final medium = [for (final d in days) if (c.dailyKindOn(d) == ClipLength.medium) d];
  final long = [for (final d in days) if (c.dailyKindOn(d) == ClipLength.long) d];
  final short = [for (final d in days) if (c.dailyKindOn(d) == ClipLength.short) d];
  final parts = [
    if (medium.isNotEmpty) 'مقطع متوسط ${when(medium)}',
    if (long.isNotEmpty) 'مقطع طويل ${when(long)}',
    if (short.isNotEmpty) 'مقطع قصير ${medium.isEmpty && long.isEmpty ? when(short) : 'في باقي الأيام'}',
  ];
  return '${[for (var i = 0; i < parts.length; i++) i == 0 ? parts[i] : 'و${parts[i]}'].join('، ')}.';
}

/// The home card, shown when reminders are on but the phone refused notifications at the first start:
/// it offers to ask again. Refused a second time, it says where to allow them in the phone's settings.
class ReminderPromptCard extends StatelessWidget {
  const ReminderPromptCard({super.key});

  @override
  Widget build(BuildContext context) {
    final reminders = AppScope.of(context).reminders;
    if (reminders == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: reminders,
      builder: (context, _) {
        if (!reminders.shouldAsk) return const SizedBox.shrink();
        final again = reminders.askedAgain;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(again ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
                      color: context.colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(again ? 'الإشعارات مقفلة لسُبُل' : 'نذكّرك بمقطع كل يوم؟',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(again ? _settingsHelp : explanation(reminders.config),
                    style: TextStyle(color: context.colors.muted, height: 1.6)),
                const SizedBox(height: 12),
                if (again)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton(onPressed: reminders.dismissCard, child: const Text('حسنًا')),
                  )
                else
                  ButtonRow(minWidth: 240, children: [
                    FilledButton(onPressed: () => reminders.answer(true), child: const Text('نعم، ذكّرني')),
                    TextButton(onPressed: () => reminders.answer(false), child: const Text('ليس الآن')),
                  ]),
              ]),
            ),
          ),
        );
      },
    );
  }

  static const _settingsHelp = 'الهاتف لم يعد يعرض طلب الإذن. لتصلك التذكيرات افتح إعدادات الهاتف ← التطبيقات ← سُبُل ← '
      'الإشعارات، ثم فعّلها. ويمكنك إيقاف أي تذكير متى شئت من زر الجرس.';

  static String explanation(ReminderConfig c) {
    final parts = <String>[
      if (c.daily.enabled) dailyPlanText(c),
      if (c.suggest.enabled)
        '${c.daily.enabled ? 'و' : ''}دعوة لتقترح مقطعًا نفعك (${weekdaysLabel(c.suggest.days)}).',
    ];
    return '${parts.join(' ')} اسمح لسُبُل بالإشعارات لتصلك. تغيّر الوقت أو توقفها متى شئت من زر الجرس في الأعلى.';
  }
}
