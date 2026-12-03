// Runs the scenario kit against a running backend (dev profile, for dev sign-in):
//
//   dart run tool/scenarios.dart                      all checks against http://localhost:8080
//   dart run tool/scenarios.dart admin review         just those
//   dart run tool/scenarios.dart seed                 add demo data to click through
//   dart run tool/scenarios.dart --base http://10.0.2.2:8080 --report scenario-report.md
//   dart run tool/scenarios.dart --list
//
// Exit code 0 when every step passed. The same scenarios run in the app: Account › فحص الخادم.
import 'dart:io';

import 'package:subul/dev/scenarios/scenarios.dart';

Future<void> main(List<String> args) async {
  var base = Uri.parse('http://localhost:8080');
  String? reportPath;
  final ids = <String>[];
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--base':
        base = Uri.parse(args[++i]);
      case '--report':
        reportPath = args[++i];
      case '--list':
        for (final s in allScenarios) {
          stdout.writeln('${s.id.padRight(10)} ${s.title}');
        }
        stdout.writeln('${'all'.padRight(10)} every scenario above except seed');
        exit(0);
      default:
        ids.add(args[i]);
    }
  }

  final List<Scenario> picked;
  try {
    picked = pickScenarios(ids);
  } on ArgumentError catch (e) {
    stderr.writeln(e.message);
    exit(2);
  }

  stdout.writeln('Backend: $base · scenarios: ${picked.map((s) => s.id).join(', ')}');
  String? current;
  final results = await ScenarioRunner(base).run(picked, onStep: (s) {
    if (s.scenario != current) {
      current = s.scenario;
      stdout.writeln('\n== ${s.scenario}');
    }
    stdout.writeln('  ${s.ok ? 'PASS' : 'FAIL'}  ${s.name} — ${s.detail}');
  });

  stdout.writeln();
  for (final r in results) {
    stdout.writeln('${r.passed ? 'PASS' : 'FAIL'}  ${r.scenario.id.padRight(10)} '
        '${r.steps.length} steps${r.failed > 0 ? ', ${r.failed} failed' : ''}');
  }
  final total = results.fold<int>(0, (n, r) => n + r.steps.length);
  final failed = results.fold<int>(0, (n, r) => n + r.failed);
  stdout.writeln(failed == 0 ? 'ALL $total STEPS PASSED' : '$failed OF $total STEPS FAILED');
  if (reportPath != null) {
    File(reportPath).writeAsStringSync(ScenarioRunner.report(results, baseUrl: base));
    stdout.writeln('Report: ${File(reportPath).absolute.path}');
  }
  exit(failed == 0 && results.every((r) => r.passed) ? 0 : 1);
}
