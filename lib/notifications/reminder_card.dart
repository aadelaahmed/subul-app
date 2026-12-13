import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../models/models.dart';
import 'reminder_config.dart';

// The home card for a refused notification permission, and the daily plan in words. The reminders screen that was
// here (switches and times for each reminder, broadcasts and account notifications) was removed in N26: everything
// follows the server's settings, and only the phone's own settings turn notifications off.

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
      'الإشعارات، ثم فعّلها.';

  static String explanation(ReminderConfig c) {
    final parts = <String>[
      if (c.daily.enabled) dailyPlanText(c),
      if (c.suggest.enabled)
        '${c.daily.enabled ? 'و' : ''}دعوة لتقترح مقطعًا نفعك (${weekdaysLabel(c.suggest.days)}).',
    ];
    return '${parts.join(' ')} اسمح لسُبُل بالإشعارات لتصلك.';
  }
}
