import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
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

  /// The confirm button of «تسجيل الخروج؟» (doc 41: Adel asked for a confirmation on his phone).
  static const signOutConfirm = 'خروج';

  Future<void> _signOut(BuildContext context) async {
    final scope = AppScope.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text('اقتراحاتك محفوظة في حسابك، وتجدها حين تدخل مرة أخرى.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(signOutConfirm)),
        ],
      ),
    );
    if (sure != true) return;
    await scope.broadcasts?.beforeSignOut(); // while still signed in: this phone stops getting the account's news (N19)
    await scope.session.signOut();
    await scope.google.signOut(); // so the next sign-in shows the account picker again
  }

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
    final scope = AppScope.of(context);
    final session = scope.session;
    final appearance = scope.appearance;
    final colors = context.colors;
    return LitBody(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.isSignedIn) return const SignInView(showAppearance: true);
          final user = session.user;
          final rows = <Widget>[
            if (session.isAdmin) ...[
              GroupRow(
                icon: Icons.grid_view_rounded,
                title: 'لوحة التحكم',
                subtitle: 'للمشرف: الأبواب ومقاطعها، أضف ورتّب وانشر',
                onTap: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AdminDashboardScreen())),
              ),
              _ReviewRow(pending: scope.pendingReviews),
            ],
            if (scope.reminders?.supported ?? false)
              GroupRow(
                icon: Icons.notifications_none,
                title: 'التذكيرات',
                subtitle: 'مقطع اليوم ودعوة الاقتراح: شغّلها أو غيّر وقتها',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
              ),
            if (appearance != null) AppearanceSection(appearance: appearance, card: false),
            if (AppConfig.devLogin)
              GroupRow(
                icon: Icons.health_and_safety_outlined,
                title: 'فحص الخادم',
                subtitle: 'للتطوير: يجرّب التطبيق كاملًا مع الخادم',
                onTap: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackendCheckScreen())),
              ),
          ];
          return ListView(padding: EdgeInsets.fromLTRB(20, 18, 20, 28 + MediaQuery.paddingOf(context).bottom), children: [
            const PageHeader(title: 'حسابي', back: false, padding: EdgeInsets.only(bottom: 8)),
            _Profile(name: user?.displayName, email: user?.email),
            const SizedBox(height: 14),
            if (rows.isNotEmpty) GroupCard(children: rows),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الخروج'),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: colors.error, // the text red: readable on both grounds
                  minimumSize: const Size.fromHeight(48),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, fontFamily: kUiFont)),
              onPressed: () => _deleteAccount(context),
              child: const Text('حذف الحساب'),
            ),
          ]);
        },
      ),
    );
  }
}

/// The signed-in person: the first letter of their name in a lit circle, the name, and the email.
class _Profile extends StatelessWidget {
  const _Profile({required this.name, required this.email});

  final String? name;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shown = (name == null || name!.trim().isEmpty) ? null : name!.trim();
    return Row(children: [
      ExcludeSemantics(
        child: Container(
          width: 72,
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.accent,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: colors.accent.withValues(alpha: 0.18), spreadRadius: 6),
              BoxShadow(color: colors.accent.withValues(alpha: 0.35), blurRadius: 30),
            ],
          ),
          child: Text(shown == null ? 'س' : String.fromCharCode(shown.runes.first),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                  fontFamily: kDisplayFont, fontSize: 28, fontWeight: FontWeight.w800, color: colors.onAccent)),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(shown ?? 'حسابي',
              style: TextStyle(
                  fontFamily: kDisplayFont, fontSize: 22, fontWeight: FontWeight.w800, height: 1.4, color: colors.ink)),
          if (email != null)
            Text(email!, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 14, color: colors.muted)),
        ]),
      ),
    ]);
  }
}

/// "مراجعة الاقتراحات" with the number waiting, refreshed when the admin comes back from reviewing.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.pending});

  final PendingReviews? pending;

  @override
  Widget build(BuildContext context) {
    final p = pending;
    if (p == null) return _row(context, 0);
    return ListenableBuilder(listenable: p, builder: (context, _) => _row(context, p.count));
  }

  Widget _row(BuildContext context, int count) => GroupRow(
        icon: Icons.fact_check_outlined,
        title: 'مراجعة الاقتراحات',
        subtitle: count == 0
            ? 'للمشرف: اقبل أو ارفض ما أرسله المستخدمون'
            : '${count == 1 ? 'اقتراح واحد ينتظر' : '$count اقتراحات تنتظر'} المراجعة',
        badge: count,
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen()));
          await pending?.refresh();
        },
      );
}
