import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import 'scenarios/scenarios.dart';

/// Developer screen (Account › فحص الخادم, debug builds only): runs the scenario kit against the
/// configured backend and shows PASS/FAIL per step. "Demo data" fills the backend with content to
/// click through. Needs the backend running with the dev profile (dev sign-in).
class BackendCheckScreen extends StatefulWidget {
  const BackendCheckScreen({super.key, this.baseUrl});

  /// Defaults to [AppConfig.apiBaseUrl].
  final Uri? baseUrl;

  @override
  State<BackendCheckScreen> createState() => _BackendCheckScreenState();
}

class _BackendCheckScreenState extends State<BackendCheckScreen> {
  final Set<String> _selected = {for (final s in checkScenarios) s.id};
  final List<CheckStep> _steps = [];
  List<ScenarioResult>? _results;
  bool _running = false;

  Uri get _base => widget.baseUrl ?? AppConfig.apiBaseUrl;

  Future<void> _run(List<Scenario> scenarios) async {
    setState(() {
      _steps.clear();
      _results = null;
      _running = true;
    });
    final results = await ScenarioRunner(_base).run(scenarios, onStep: (s) {
      if (mounted) setState(() => _steps.add(s));
    });
    if (mounted) {
      setState(() {
        _results = results;
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final failed = _steps.where((s) => !s.ok).length;
    return Scaffold(
      appBar: AppBar(title: const Text('فحص الخادم')),
      body: Directionality(
        textDirection: TextDirection.ltr, // technical log: left to right
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Text('Server: $_base\nNeeds the backend running with the dev profile.'),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in checkScenarios)
              FilterChip(
                label: Text(s.id),
                tooltip: s.title,
                selected: _selected.contains(s.id),
                onSelected: _running
                    ? null
                    : (on) => setState(() => on ? _selected.add(s.id) : _selected.remove(s.id)),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton(
                onPressed: _running || _selected.isEmpty
                    ? null
                    : () => _run(checkScenarios.where((s) => _selected.contains(s.id)).toList()),
                child: Text(_running ? 'Running…' : 'Run checks'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _running ? null : () => _run(const [seedDemo]),
              child: const Text('Demo data'),
            ),
          ]),
          if (results != null) ...[
            const SizedBox(height: 12),
            Text(
              failed == 0 ? 'All ${_steps.length} steps passed' : '$failed of ${_steps.length} steps failed',
              style: TextStyle(fontWeight: FontWeight.bold, color: failed == 0 ? Colors.green : Colors.red),
            ),
            for (final r in results)
              Text('${r.passed ? 'PASS' : 'FAIL'}  ${r.scenario.id}: ${r.steps.length} steps'
                  '${r.failed > 0 ? ', ${r.failed} failed' : ''}'),
          ],
          const SizedBox(height: 8),
          for (final s in _steps)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(s.ok ? Icons.check_circle : Icons.cancel, color: s.ok ? Colors.green : Colors.red),
              title: Text('[${s.scenario}] ${s.name}'),
              subtitle: Text(s.detail),
            ),
        ]),
      ),
    );
  }
}
