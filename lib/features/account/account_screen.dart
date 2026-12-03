import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/theme.dart';
import '../../common/messages.dart';
import '../../core/api_exception.dart';
import '../../core/config.dart';
import '../../dev/backend_check_screen.dart';
import '../admin/dashboard_screen.dart';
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
            style: FilledButton.styleFrom(backgroundColor: SubulColors.rejectedFg),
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
    return SafeArea(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.isSignedIn) return const SignInView();
          final user = session.user;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 24), children: [
            Text(user?.displayName ?? 'حسابي', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            if (user?.email != null) ...[
              const SizedBox(height: 4),
              Text(user!.email!, textDirection: TextDirection.ltr, style: const TextStyle(color: SubulColors.muted)),
            ],
            const SizedBox(height: 20),
            if (session.isAdmin) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.dashboard_outlined, color: SubulColors.primary),
                  title: const Text('لوحة التحكم'),
                  subtitle: const Text('للمشرف: الأبواب ومقاطعها، أضف ورتّب وانشر'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminDashboardScreen())),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.fact_check_outlined, color: SubulColors.primary),
                  title: const Text('مراجعة الاقتراحات'),
                  subtitle: const Text('للمشرف: اقبل أو ارفض ما أرسله المستخدمون'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen())),
                ),
              ),
            ],
            if (AppConfig.devLogin) ...[
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.health_and_safety_outlined, color: SubulColors.muted),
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
              style: TextButton.styleFrom(foregroundColor: SubulColors.rejectedFg),
              onPressed: () => _deleteAccount(context),
              child: const Text('حذف الحساب'),
            ),
          ]);
        },
      ),
    );
  }
}
