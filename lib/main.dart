import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api/admin_api.dart';
import 'api/subul_api.dart';
import 'app/app_scope.dart';
import 'app/appearance.dart';
import 'app/home_shell.dart';
import 'app/length_bands.dart';
import 'app/link_sites.dart';
import 'app/theme.dart';
import 'core/api_client.dart';
import 'core/config.dart';
import 'core/google_auth.dart';
import 'core/session.dart';
import 'features/admin/pending_reviews.dart';
import 'notifications/local_notifier.dart';
import 'notifications/reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  await session.load();
  final appearance = Appearance(store: const SecureTokenStore());
  await appearance.load(); // before the first frame, so the app opens in the chosen look

  final client = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    token: () => session.token,
    onUnauthorized: session.signOut, // token rejected (expired, user deleted): back to signed-out
  );
  final api = SubulApi(client);

  if (session.isSignedIn) {
    try {
      session.refreshUser(await api.me());
    } catch (_) {
      // Offline, or signed out by onUnauthorized: browsing still works.
    }
  }

  final admin = AdminApi(client);
  final reminders = Reminders(api: api, notifier: LocalNotifier(), store: const SecureTokenStore());
  unawaited(reminders.start()); // never holds up the first screen; a tap that started the app waits in `tapped`
  unawaited(refreshLengthBands(api)); // the minutes under قصير / متوسط / طويل
  unawaited(refreshLinkSites(api)); // which sites go in the video field and which in the audio field
  final pending = PendingReviews(admin: admin, session: session);
  session.addListener(pending.refresh); // signed in as admin, or signed out

  runApp(SubulApp(
    session: session,
    api: api,
    admin: admin,
    google: GoogleSignInTokens(),
    reminders: reminders,
    pendingReviews: pending,
    appearance: appearance,
  ));
}

class SubulApp extends StatelessWidget {
  const SubulApp({
    super.key,
    required this.session,
    required this.api,
    required this.admin,
    required this.google,
    this.reminders,
    this.pendingReviews,
    this.appearance,
  });

  final Session session;
  final SubulApi api;
  final AdminApi admin;
  final GoogleIdTokens google;
  final Reminders? reminders;
  final PendingReviews? pendingReviews;

  /// Light, dark or the phone's setting; null (tests) = light only.
  final Appearance? appearance;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      api: api,
      admin: admin,
      session: session,
      google: google,
      reminders: reminders,
      pendingReviews: pendingReviews,
      appearance: appearance,
      child: ListenableBuilder(
        listenable: appearance ?? const AlwaysStoppedAnimation<double>(0),
        builder: (context, _) => MaterialApp(
        title: 'سُبُل',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: appearance?.mode ?? ThemeMode.light,
        // Status bar icons follow the look, also on screens without an app bar (home, account).
        builder: (context, page) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: page!,
        ),
        // Arabic only for now: right-to-left layout and Arabic texts in built-in widgets.
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
        ),
      ),
    );
  }
}
