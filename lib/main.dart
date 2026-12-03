import 'package:material_ui/material_ui.dart';

import 'api/admin_api.dart';
import 'api/subul_api.dart';
import 'app/app_scope.dart';
import 'app/home_shell.dart';
import 'app/theme.dart';
import 'core/api_client.dart';
import 'core/config.dart';
import 'core/google_auth.dart';
import 'core/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  await session.load();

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

  runApp(SubulApp(session: session, api: api, admin: AdminApi(client), google: GoogleSignInTokens()));
}

class SubulApp extends StatelessWidget {
  const SubulApp({super.key, required this.session, required this.api, required this.admin, required this.google});

  final Session session;
  final SubulApi api;
  final AdminApi admin;
  final GoogleIdTokens google;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      api: api,
      admin: admin,
      session: session,
      google: google,
      child: MaterialApp(
        title: 'سُبُل',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Arabic only for now: right-to-left layout and Arabic texts in built-in widgets.
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
      ),
    );
  }
}
