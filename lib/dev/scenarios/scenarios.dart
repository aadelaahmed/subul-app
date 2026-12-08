/// Every scenario, by id. `all` runs the checks; `seed` only adds demo data and runs on request.
library;

import 'admin_content_scenario.dart';
import 'browse_scenario.dart';
import 'length_scenario.dart';
import 'links_scenario.dart';
import 'picture_scenario.dart';
import 'review_scenario.dart';
import 'scenario.dart';
import 'security_scenario.dart';
import 'seed_demo_scenario.dart';
import 'suggestions_scenario.dart';

export 'scenario.dart';

/// The checks, in the order `all` runs them.
const List<Scenario> checkScenarios = [
  BrowseScenario(),
  AdminContentScenario(),
  SuggestionsScenario(),
  ReviewScenario(),
  LinksScenario(),
  PictureScenario(),
  LengthScenario(),
  SecurityScenario(),
];

const List<Scenario> allScenarios = [...checkScenarios, seedDemo];

/// Adds demo content; never part of `all`.
const Scenario seedDemo = SeedDemoScenario();

/// Resolves ids from the command line; `all` means [checkScenarios]. Throws on an unknown id.
List<Scenario> pickScenarios(Iterable<String> ids) {
  final picked = <Scenario>[];
  for (final id in ids.isEmpty ? const ['all'] : ids) {
    if (id == 'all') {
      picked.addAll(checkScenarios);
      continue;
    }
    final match = allScenarios.where((s) => s.id == id).firstOrNull;
    if (match == null) {
      throw ArgumentError('Unknown scenario "$id". Known: all, ${allScenarios.map((s) => s.id).join(', ')}');
    }
    picked.add(match);
  }
  return picked;
}
