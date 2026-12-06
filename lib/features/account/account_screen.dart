import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/messages.dart';
import '../../core/api_exception.dart';
import '../../core/config.dart';
import '../../dev/backend_check_screen.dart';
import '../../notifications/reminders_screen.dart';
import '../admin/dashboard_screen.dart';
import '../admin/pending_reviews.dart';
import '../admin/review_screen.dart';
import 'sign_in_view.dart';

/// "حسابي": sign-in when signed out; the user's name, admin tools and sign-out when signed in.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  /// Shown when deleting answers 401: we can't tell "already deleted" from "session ended".
  static const accountGoneMessage = 'انتهت جلستك أو حُذف حسابك بالفعل. سجّلنا خروجك من هذا الجهاز.';

  Future<void> _deleteAccount(BuildContext context) async {
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الحساب؟'),
        content: const Text('يُحذف حسابك وكل اقتراحاتك نهائيًا، ولا يمكن التراجع. '
            'المقاطع التي قُبلت من اقتراحاتك تبقى في التطبيق دون اسمك. '
            'يمكنك التصفح بعدها بلا حساب.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('احذف حسابي'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await scope.api.deleteMe();
      await scope.session.signOut();
      await scope.google.signOut();
      messenger.showSnackBar(const SnackBar(content: Text('حُذف حسابك.')));
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        // The server no longer accepts this sign-in: the account was already deleted (e.g. a retry
        // after a lost response) or the session ended. Either way, finish signing out cleanly.
        await scope.session.signOut();
        await scope.google.signOut();
        messenger.showSnackBar(const SnackBar(content: Text(accountGoneMessage)));
        return;
      }
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final appearance = AppScope.of(context).appearance;
    final colors = context.colors;
    return SafeArea(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.isSignedIn) return const SignInView(showAppearance: true);
          final user = session.user;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 24), children: [
            Text(user?.displayName ?? 'حسابي', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            if (user?.email != null) ...[
              const SizedBox(height: 4),
              Text(user!.email!, textDirection: TextDirection.ltr, style: TextStyle(color: colors.muted)),
            ],
            const SizedBox(height: 20),
            if (session.isAdmin) ...[
              Card(
                child: ListTile(
                  leading: Icon(Icons.dashboard_outlined, color: colors.primary),
                  title: const Text('لوحة التحكم'),
                  subtitle: const Text('للمشرف: الأبواب ومقاطعها، أضف ورتّب وانشر'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminDashboardScreen())),
                ),
              ),
              const SizedBox(height: 10),
              Card(child: _ReviewTile(pending: AppScope.of(context).pendingReviews)),
            ],
            if (AppScope.of(context).reminders?.supported ?? false) ...[
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: Icon(Icons.notifications_none, color: colors.primary),
                  title: const Text('التذكيرات'),
                  subtitle: const Text('مقطع اليوم ودعوة الاقتراح: شغّلها أو غيّر وقتها'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
                ),
              ),
            ],
            if (appearance != null) ...[
              const SizedBox(height: 10),
              AppearanceSection(appearance: appearance),
            ],
            if (AppConfig.devLogin) ...[
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: Icon(Icons.health_and_safety_outlined, color: colors.muted),
                  title: const Text('فحص الخادم'),
                  subtitle: const Text('للتطوير: يجرّب التطبيق كاملًا مع الخادم'),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackendCheckScreen())),
                ),
              ),
            ],
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () async {
                final google = AppScope.of(context).google;
                await session.signOut();
                await google.signOut(); // so the next sign-in shows the account picker again
              },
              child: const Text('تسجيل الخروج'),
            ),
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: colors.rejectedFg),
              onPressed: () => _deleteAccount(context),
              child: const Text('حذف الحساب'),
            ),
          ]);
        },
      ),
    );
  }
}

/// "مراجعة الاقتراحات" with the number waiting, refreshed when the admin comes back from reviewing.
class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.pending});

  final PendingReviews? pending;

  @override
  Widget build(BuildContext context) {
    final p = pending;
    if (p == null) return _tile(context, 0);
    return ListenableBuilder(listenable: p, builder: (context, _) => _tile(context, p.count));
  }

  Widget _tile(BuildContext context, int count) => ListTile(
        leading: Icon(Icons.fact_check_outlined, color: context.colors.primary),
        title: const Text('مراجعة الاقتراحات'),
        subtitle: Text(count == 0
            ? 'للمشرف: اقبل أو ارفض ما أرسله المستخدمون'
            : '${count == 1 ? 'اقتراح واحد ينتظر' : '$count اقتراحات تنتظر'} المراجعة'),
        trailing: count == 0
            ? const Icon(Icons.chevron_right)
            : Badge.count(count: count, child: const Icon(Icons.chevron_right)),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen()));
          await pending?.refresh();
        },
      );
}
