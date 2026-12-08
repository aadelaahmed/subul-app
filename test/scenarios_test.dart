import 'package:flutter_test/flutter_test.dart';
import 'package:subul/dev/scenarios/scenarios.dart';

import 'helpers.dart';

/// A scenario with one of each outcome, to test the kit itself without a backend.
class _Mixed extends Scenario {
  const _Mixed();

  @override
  String get id => 'mixed';

  @override
  String get title => 'One of each';

  @override
  Future<void> run(ScenarioRun r) async {
    await r.step('Home loads', r.api.babs, (l) => '${l.length} abwab');
    await r.step('Missing clip loads', () => r.api.clip(5));
    await r.expectError('Missing clip is 404', 404, () => r.api.clip(5));
    await r.expectError('Home is 404 (wrong on purpose)', 404, r.api.babs);
    r.check('Plain check', true, 'fine');
  }
}

class _Crashes extends Scenario {
  const _Crashes();

  @override
  String get id => 'crash';

  @override
  String get title => 'Throws';

  @override
  Future<void> run(ScenarioRun r) async => throw StateError('boom');
}

void main() {
  test('steps, checks and expected errors are recorded as PASS or FAIL', () async {
    final backend = FakeBackend()..on('GET /api/v1/babs', [babJson(1, 'sabr', 'الصبر')]);
    final seen = <CheckStep>[];
    final results = await ScenarioRunner(Uri.parse('http://x'), httpClient: backend.client)
        .run(const [_Mixed(), _Crashes()], onStep: seen.add);

    expect(seen.map((s) => s.ok).toList(), [true, false, true, false, true, false]);
    expect(seen.first.detail, '1 abwab');
    expect(seen[3].detail, contains('expected HTTP 404, got success'));
    expect(results[0].failed, 2);
    expect(results[0].passed, isFalse);
    expect(results[1].steps.single.detail, contains('boom'));

    final report = ScenarioRunner.report(results, baseUrl: Uri.parse('http://x'), at: DateTime(2026, 12, 2));
    expect(report, contains('| `mixed` One of each | FAIL (2) | 5 |'));
    expect(report, contains('**3 of 6 steps failed.**'));
    expect(report, contains('- **FAIL** Missing clip loads'));
  });

  test('scenario ids resolve, all leaves the demo data out', () {
    expect(pickScenarios([]).map((s) => s.id).toList(), ['browse', 'admin', 'suggest', 'review', 'links', 'pictures', 'length', 'security']);
    expect(pickScenarios(['review', 'seed']).map((s) => s.id).toList(), ['review', 'seed']);
    expect(() => pickScenarios(['nope']), throwsArgumentError);
    expect(allScenarios.map((s) => s.id).toSet().length, allScenarios.length);
  });

  test('every request of a run carries the signed-in token', () async {
    final backend = FakeBackend()
      ..on('POST /api/v1/auth/dev', {
        'accessToken': 'tok-1',
        'expiresAt': '2030-01-01T00:00:00Z',
        'user': {'id': 7, 'displayName': 'Admin', 'role': 'ADMIN'},
      })
      ..on('GET /api/v1/admin/babs', []);
    await ScenarioRunner(Uri.parse('http://x'), httpClient: backend.client).run(const [_SignsIn()]);
    expect(backend.requests.last.headers['Authorization'], 'Bearer tok-1');
  });
}

class _SignsIn extends Scenario {
  const _SignsIn();

  @override
  String get id => 'signs-in';

  @override
  String get title => 'Signs in';

  @override
  Future<void> run(ScenarioRun r) async {
    await r.signIn('Admin', asAdmin: true);
    await r.step('Admin list', r.admin.babs);
  }
}
