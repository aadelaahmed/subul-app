// The scenario kit: named, repeatable flows that drive a running backend exactly as the app does.
// Pure Dart (no Flutter imports), so the same scenarios run from the command line
// (`dart run tool/scenarios.dart`) and inside the app (Account › فحص الخادم).
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../api/admin_api.dart';
import '../../api/subul_api.dart';
import '../../core/api_client.dart';
import '../../core/api_exception.dart';
import '../../models/models.dart';

/// One checked step and how it went.
class CheckStep {
  CheckStep(this.scenario, this.name, this.ok, this.detail);

  final String scenario;
  final String name;
  final bool ok;
  final String detail;

  @override
  String toString() => '${ok ? 'PASS' : 'FAIL'}  [$scenario] $name — $detail';
}

typedef StepListener = void Function(CheckStep step);

/// A named flow. Each one creates its own data (tagged, so runs never collide) and leaves nothing
/// published that a user would notice, except `seed-demo`, whose whole point is demo content.
abstract class Scenario {
  const Scenario();

  /// Short id for the command line, e.g. `admin`.
  String get id;

  /// One line saying what the scenario proves.
  String get title;

  Future<void> run(ScenarioRun r);
}

/// Everything a scenario needs: API clients, sign-in as different people, and step/check helpers
/// that record PASS/FAIL instead of stopping at the first problem.
class ScenarioRun {
  ScenarioRun(this.baseUrl, this.scenario, [this._listener, this._httpClient]);

  final Uri baseUrl;
  final Scenario scenario;
  final StepListener? _listener;
  final http.Client? _httpClient;
  final List<CheckStep> steps = [];

  /// Unique per run: names, slugs and users made by this run carry it.
  final String tag = Random().nextInt(1 << 30).toRadixString(36);

  String? _token;
  late final ApiClient client = ApiClient(baseUrl: baseUrl, httpClient: _httpClient, token: () => _token);
  late final SubulApi api = SubulApi(client);
  late final AdminApi admin = AdminApi(client);

  bool get failed => steps.any((s) => !s.ok);

  void _record(String name, bool ok, String detail) {
    final s = CheckStep(scenario.id, name, ok, detail);
    steps.add(s);
    _listener?.call(s);
  }

  /// Runs [action]; PASS with [describe]'s text, or FAIL with the error. Returns null on failure.
  Future<T?> step<T>(String name, Future<T> Function() action, [String Function(T)? describe]) async {
    try {
      final result = await action();
      _record(name, true, describe == null ? 'ok' : describe(result));
      return result;
    } catch (e) {
      _record(name, false, '$e');
      return null;
    }
  }

  /// A plain assertion.
  void check(String name, bool condition, [String detail = '']) => _record(name, condition, detail);

  /// Passes when [call] fails with HTTP [status] (and [also], if given, holds for the error).
  Future<void> expectError(String name, int status, Future<Object?> Function() call,
      {bool Function(ApiException e)? also}) async {
    try {
      await call();
      _record(name, false, 'expected HTTP $status, got success');
    } on ApiException catch (e) {
      final ok = e.statusCode == status && (also == null || also(e));
      _record(name, ok, 'HTTP ${e.statusCode}: ${e.message}');
    } catch (e) {
      _record(name, false, '$e');
    }
  }

  /// Signs in with the backend's dev sign-in and uses that token from now on.
  Future<LoginResponse?> signIn(String name, {bool asAdmin = false}) async {
    final login = await step('Sign in as $name${asAdmin ? ' (admin)' : ''}', () => api.devSignIn(name, admin: asAdmin),
        (r) => 'user ${r.user.id}, role ${r.user.role}');
    if (login != null) _token = login.accessToken;
    return login;
  }

  /// Switches to an earlier sign-in, or to no sign-in at all (null).
  void use(LoginResponse? login) => _token = login?.accessToken;

  /// Sends this exact token from now on (for checks with broken or missing tokens).
  void useToken(String? token) => _token = token;

  /// A random, valid-looking YouTube id, so every run works on new videos.
  String videoId() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
    final r = Random();
    return List.generate(11, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// A raw request, for what the typed clients do not cover (CORS preflights).
  Future<http.Response> raw(String method, String path, Map<String, String> headers) async {
    final c = _httpClient ?? http.Client();
    try {
      final request = http.Request(method, client.uri(path))..headers.addAll(headers);
      return await http.Response.fromStream(await c.send(request));
    } finally {
      if (_httpClient == null) c.close();
    }
  }

  void close() => client.close();
}

/// True when compiled for the browser (where scripts may not set headers like Origin).
const bool runningOnWeb = identical(0, 0.0);

/// How one scenario went.
class ScenarioResult {
  ScenarioResult(this.scenario, this.steps, this.elapsed);

  final Scenario scenario;
  final List<CheckStep> steps;
  final Duration elapsed;

  int get failed => steps.where((s) => !s.ok).length;
  bool get passed => failed == 0 && steps.isNotEmpty;
}

/// Runs scenarios one after another and collects the results.
class ScenarioRunner {
  ScenarioRunner(this.baseUrl, {this.httpClient});

  final Uri baseUrl;

  /// For tests; real runs open their own connections.
  final http.Client? httpClient;

  Future<List<ScenarioResult>> run(List<Scenario> scenarios, {StepListener? onStep}) async {
    final results = <ScenarioResult>[];
    for (final scenario in scenarios) {
      final watch = Stopwatch()..start();
      final run = ScenarioRun(baseUrl, scenario, onStep, httpClient);
      try {
        await scenario.run(run);
      } catch (e) {
        run.check('Scenario finished without crashing', false, '$e');
      } finally {
        if (httpClient == null) run.close();
      }
      results.add(ScenarioResult(scenario, run.steps, watch.elapsed));
    }
    return results;
  }

  /// A Markdown report: a summary table, then every step of every scenario.
  static String report(List<ScenarioResult> results, {required Uri baseUrl, DateTime? at}) {
    final b = StringBuffer()
      ..writeln('# Subul scenario report')
      ..writeln()
      ..writeln('Backend: `$baseUrl` · ${(at ?? DateTime.now()).toIso8601String()}')
      ..writeln()
      ..writeln('| Scenario | Result | Steps | Time |')
      ..writeln('|---|---|---|---|');
    for (final r in results) {
      b.writeln('| `${r.scenario.id}` ${r.scenario.title} | ${r.passed ? 'PASS' : 'FAIL (${r.failed})'} '
          '| ${r.steps.length} | ${(r.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s |');
    }
    final total = results.fold<int>(0, (n, r) => n + r.steps.length);
    final failed = results.fold<int>(0, (n, r) => n + r.failed);
    b
      ..writeln()
      ..writeln(failed == 0 ? '**All $total steps passed.**' : '**$failed of $total steps failed.**');
    for (final r in results) {
      b
        ..writeln()
        ..writeln('## ${r.scenario.id}: ${r.scenario.title}')
        ..writeln();
      for (final s in r.steps) {
        b.writeln('- ${s.ok ? 'PASS' : '**FAIL**'} ${s.name} — ${s.detail.replaceAll('\n', ' ')}');
      }
    }
    return b.toString();
  }
}
