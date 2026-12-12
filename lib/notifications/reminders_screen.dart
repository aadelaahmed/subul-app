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
    const header = PageHeader(title: 'التذكيرات', back: true, padding: EdgeInsets.fromLTRB(0, 12, 0, 12));
    return Scaffold(
      body: LitBody(
        child: reminders == null || !reminders.supported
          ? ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: const [
              header,
              EmptyView(message: 'التذكيرات متاحة في تطبيق الهاتف.'),
            ])
          : ListenableBuilder(
              listenable: reminders,
              builder: (context, _) {
                final config = reminders.config;
                return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
                  header,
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
                  if (config.daily.enabled && config.suggest.enabled) const SizedBox(height: 14),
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
                  const BroadcastsSwitch(),
                  const AccountPushSwitch(),
                  if (config.anyEnabled) ...[
                    const SizedBox(height: 16),
                    Text('تصلك التذكيرات على هذا الجهاز فقط. يمكنك إيقافها في أي وقت.',
                        style: TextStyle(fontSize: 14.5, height: 1.6, color: context.colors.muted)),
                  ],
                ]);
              },
            ),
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
    final colors = context.colors;
    final when = '${weekdaysLabel(spec.days)} · ${timeOfDayLabel(time.$1, time.$2)}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            minVerticalPadding: 14,
            title: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.ink)),
            subtitle: Text(subtitle, style: TextStyle(fontSize: 14.5, color: colors.muted, height: 1.55)),
            value: on,
            onChanged: onChanged,
          ),
          if (on) ...[
            Divider(height: 1, thickness: 1, color: colors.line),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _pickTime(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    Icon(Icons.schedule, color: colors.ink),
                    const SizedBox(width: 10),
                    // The time, then «غيّر الوقت»; at large text the second goes under the first.
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(when, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: colors.ink)),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.edit_outlined, size: 18, color: colors.primary),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text('غيّر الوقت',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: colors.primary,
                                    decoration: TextDecoration.underline,
                                    decorationColor: colors.primary,
                                  )),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ],
        ]),
      ),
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
/// ومقطع قصير في باقي الأيام، كل يوم من باب مختلف". Without a plan (an older server), the reminder's own
/// text (in general words when it names the bab).
String dailyPlanText(ReminderConfig c) {
  final lengths = c.dailyLengths;
  if (!lengths.enabled) {
    if (c.daily.body.contains(ReminderConfig.babSlot)) {
      return c.randomBab ? 'مقطع كل يوم من باب مختلف.' : ReminderConfig.generalDailyBody;
    }
    return c.daily.body;
  }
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
  final text = [for (var i = 0; i < parts.length; i++) i == 0 ? parts[i] : 'و${parts[i]}'].join('، ');
  return c.randomBab ? '$text، كل يوم من باب مختلف.' : '$text.';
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
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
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
                        style: const TextStyle(fontFamily: kDisplayFont, fontSize: 17, fontWeight: FontWeight.w800, height: 1.5)),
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

/// «تنبيهات مهمة من سُبُل» (N18): the admin's broadcasts on this phone, on by default. Shown only where push works.
class BroadcastsSwitch extends StatelessWidget {
  const BroadcastsSwitch({super.key});

  static const title = 'تنبيهات مهمة من سُبُل';

  @override
  Widget build(BuildContext context) {
    final broadcasts = AppScope.of(context).broadcasts;
    if (broadcasts == null || !broadcasts.supported) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: broadcasts,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Card(
          child: SwitchListTile(
            value: broadcasts.on,
            onChanged: broadcasts.setOn,
            title: const Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('رسائل قليلة من فريق سُبُل، مثل مقطع مهم. تظهر أيضًا في أعلى الأبواب.'),
          ),
        ),
      ),
    );
  }
}

/// «تنبيهات حسابي» (N19): a signed-in user hears when a suggestion of theirs is accepted; an admin also hears of each
/// new suggestion. On by default; shown only where push works and someone is signed in.
class AccountPushSwitch extends StatelessWidget {
  const AccountPushSwitch({super.key});

  static const title = 'تنبيهات حسابي';

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final broadcasts = scope.broadcasts;
    if (broadcasts == null || !broadcasts.supported || !scope.session.isSignedIn) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: broadcasts,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Card(
          child: SwitchListTile(
            value: broadcasts.accountOn,
            onChanged: broadcasts.setAccountOn,
            title: const Text(title, style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(scope.session.isAdmin
                ? 'حين يُقبل اقتراحك، وحين يصل اقتراح جديد للمراجعة.'
                : 'حين يُقبل اقتراح أرسلته.'),
          ),
        ),
      ),
    );
  }
}
