import '../../models/models.dart';
import 'scenario.dart';

/// Who may do what: admin pages need an admin, private pages need a valid token, public pages
/// ignore stale tokens, and browsers are only let in from allowed origins.
class SecurityScenario extends Scenario {
  const SecurityScenario();

  @override
  String get id => 'security';

  @override
  String get title => 'Access rules: admin only, signed-in only, stale tokens, account deletion, browser origins';

  @override
  Future<void> run(ScenarioRun r) async {
    r.use(null);
    await r.expectError('No token: admin list is 401', 401, () => r.admin.babs());
    await r.expectError('No token: "who am I" is 401', 401, () => r.api.me());
    await r.expectError('No token: my suggestions is 401', 401, () => r.api.mySuggestions());

    r.useToken('not-a-real-token');
    await r.expectError('Broken token: "who am I" is 401', 401, () => r.api.me());
    await r.step('Broken token: the home screen still loads', r.api.babs, (l) => '${l.length} abwab');
    final again = await r.step('Broken token: signing in again still works',
        () => r.api.devSignIn('Security User ${r.tag}'), (l) => 'user ${l.user.id}');

    r.use(again);
    await r.expectError('User: admin abwab list is 403', 403, () => r.admin.babs());
    await r.expectError('User: creating a bab is 403', 403, () => r.admin.createBab(slug: 'nope-${r.tag}', name: 'Nope'));
    await r.expectError('User: creating a clip is 403', 403,
        () => r.admin.createClip(length: ClipLength.long, url: 'https://youtu.be/${r.videoId()}', title: 'Nope', babIds: [1]));
    await r.expectError('User: review queue is 403', 403, () => r.admin.reviewQueue());

    final admin = await r.signIn('Security Admin ${r.tag}', asAdmin: true);
    if (admin != null) {
      final me = await r.step('Admin: who am I', r.api.me, (m) => m.role);
      r.check('The admin token says admin', me?.isAdmin ?? false);
      await r.step('Admin: admin abwab list', r.admin.babs, (l) => '${l.length} abwab');
    }

    await r.expectError('Dev sign-in checks its input', 400, () => r.api.devSignIn(''));

    final leaving = await r.signIn('Security Leaving ${r.tag}');
    if (leaving != null) {
      await r.step('A user deletes their account', r.api.deleteMe);
      await r.expectError('Their token stops working at once', 401, () => r.api.me());
    }
    r.use(null);
    await r.expectError('Deleting an account needs a sign-in', 401, () => r.api.deleteMe());

    if (runningOnWeb) {
      r.check('Browser origins (skipped: a browser cannot fake the Origin header)', true, 'run from the command line');
      return;
    }
    final allowed = await r.step('Browser at localhost: preflight', () => r.raw('OPTIONS', '/api/v1/babs', {
          'Origin': 'http://localhost:5173',
          'Access-Control-Request-Method': 'GET',
        }), (res) => 'HTTP ${res.statusCode}, allow-origin ${res.headers['access-control-allow-origin']}');
    r.check('Localhost is allowed (dev profile)',
        allowed?.statusCode == 200 && allowed?.headers['access-control-allow-origin'] == 'http://localhost:5173');
    final refused = await r.step('Browser at another site: preflight', () => r.raw('OPTIONS', '/api/v1/babs', {
          'Origin': 'https://evil.example',
          'Access-Control-Request-Method': 'GET',
        }), (res) => 'HTTP ${res.statusCode}');
    r.check('Other sites are refused', refused?.statusCode == 403 && refused?.headers['access-control-allow-origin'] == null);
  }
}
