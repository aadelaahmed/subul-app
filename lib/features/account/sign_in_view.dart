import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_scope.dart';
import '../../app/appearance.dart';
import '../../app/theme.dart';
import '../../common/messages.dart';
import '../../common/widgets.dart';
import '../../core/config.dart';

/// Sign-in choices. Browsing never needs an account; signing in is only for suggesting.
class SignInView extends StatefulWidget {
  const SignInView({super.key, this.reason, this.showAppearance = false});

  /// Why the user is asked to sign in here.
  final String? reason;

  /// The account tab also offers "المظهر" here, so light/dark/the phone's setting works without an account.
  final bool showAppearance;

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _devName = TextEditingController(text: 'مستخدم تجريبي');
  bool _busy = false;

  /// On the web (N25) Google's own button signs in; its ID tokens arrive here.
  StreamSubscription<String>? _webTokens;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _webTokens ??= AppScope.of(context).google.webIdTokens.listen(_withGoogleToken);
  }

  @override
  void dispose() {
    _webTokens?.cancel();
    _devName.dispose();
    super.dispose();
  }

  void _notReady(String provider) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('الدخول بحساب $provider سيعمل بعد ربط التطبيق بحساب المطوّر.'),
      ));

  Future<void> _google() async {
    final scope = AppScope.of(context);
    if (!scope.google.available) {
      _notReady('Google');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final idToken = await scope.google.signIn();
      if (idToken == null) return; // the user closed the account picker
      await scope.session.signedIn(await scope.api.signInWithGoogle(idToken));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A sign-in from Google's web button: the token goes to our server like the phone's.
  Future<void> _withGoogleToken(String idToken) async {
    if (!mounted) return;
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await scope.session.signedIn(await scope.api.signInWithGoogle(idToken));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _devSignIn({required bool admin}) async {
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final name = _devName.text.trim().isEmpty ? 'مستخدم تجريبي' : _devName.text.trim();
      await scope.session.signedIn(await scope.api.devSignIn(name, admin: admin));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final appearance = AppScope.of(context).appearance;
    // On the web Google draws its own button, and Apple's sign-in is not set up there (N25).
    final webGoogle = AppScope.of(context).google.webButton();
    // Room for the phone's own bar at the bottom when shown on a screen of its own (the suggest form); in
    // the tabs the tab bar already keeps it, and this adds nothing.
    return ListView(padding: EdgeInsets.fromLTRB(20, 28, 20, 28 + MediaQuery.paddingOf(context).bottom), children: [
      Center(
        child: Text('سُبُل',
            style: TextStyle(
                fontFamily: kDisplayFont, fontSize: 60, fontWeight: FontWeight.w800, height: 1.3, color: colors.primary)),
      ),
      const SizedBox(height: 4),
      const Text('﴿وَالَّذِينَ جَاهَدُوا فِينَا لَنَهْدِيَنَّهُمْ سُبُلَنَا﴾',
          textAlign: TextAlign.center, style: TextStyle(fontFamily: kDisplayFont, fontSize: 19, height: 1.8)),
      Text('العنكبوت: 69', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.muted)),
      const SizedBox(height: 36),
      Text('سجّل الدخول لتقترح مقاطع',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: kDisplayFont, fontSize: 22, fontWeight: FontWeight.w800, height: 1.4, color: colors.ink)),
      const SizedBox(height: 8),
      Text(widget.reason ?? 'التصفح لا يحتاج حسابًا. الحساب فقط لإرسال اقتراحاتك ومتابعتها.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.6, color: colors.muted)),
      const SizedBox(height: 22),
      if (webGoogle != null)
        Center(child: IgnorePointer(ignoring: _busy, child: webGoogle))
      else ...[
        OutlinedButton(onPressed: _busy ? null : _google, child: const Text('المتابعة بحساب Google')),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: colors.ink, foregroundColor: colors.ground, shadowColor: Colors.transparent),
          onPressed: _busy ? null : () => _notReady('Apple'),
          child: const Text('المتابعة بحساب Apple'),
        ),
      ],
      const SizedBox(height: 16),
      Text('نحفظ اسمك وبريدك فقط. لا نعرض اقتراحاتك لأحد غير المشرف.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.muted, height: 1.6)),
      if (widget.showAppearance && appearance != null) ...[
        const SizedBox(height: 24),
        AppearanceSection(appearance: appearance),
      ],
      if (AppConfig.devLogin) ...[
        const Divider(height: 40),
        Text('للتطوير فقط (يعمل مع خادم بإعداد dev)',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: colors.muted)),
        const SizedBox(height: 8),
        TextField(controller: _devName, decoration: const InputDecoration(labelText: 'الاسم')),
        const SizedBox(height: 10),
        ButtonRow(spacing: 10, children: [
          OutlinedButton(onPressed: _busy ? null : () => _devSignIn(admin: false), child: const Text('دخول تجريبي')),
          OutlinedButton(onPressed: _busy ? null : () => _devSignIn(admin: true), child: const Text('دخول كمشرف')),
        ]),
      ],
    ]);
  }
}
