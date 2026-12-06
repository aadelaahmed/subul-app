import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import 'reminder_config.dart';
import 'reminders.dart';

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
    required this.spec,
    required this.on,
    required this.time,
    required this.onChanged,
    required this.onTime,
  });

  final String title;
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
          subtitle: Text(spec.body, style: TextStyle(color: context.colors.muted, height: 1.5)),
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

/// The one-time card on the home screen that asks whether to send reminders, before any OS dialog.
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
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.notifications_active_outlined, color: context.colors.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('نذكّرك بمقطع كل يوم؟', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(_explanation(reminders), style: TextStyle(color: context.colors.muted, height: 1.6)),
                const SizedBox(height: 12),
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

  static String _explanation(Reminders r) {
    final c = r.config;
    final parts = <String>[
      if (c.daily.enabled)
        c.daily.everyDay ? 'تذكير يومي بمقطع قصير' : 'تذكير بمقطع قصير (${weekdaysLabel(c.daily.days)})',
      if (c.suggest.enabled)
        '${c.daily.enabled ? 'و' : ''}دعوة لتقترح مقطعًا نفعك (${weekdaysLabel(c.suggest.days)})',
    ];
    return '${parts.join(' ')}. تغيّر الوقت أو توقفه متى شئت من زر الجرس في الأعلى.';
  }
}
