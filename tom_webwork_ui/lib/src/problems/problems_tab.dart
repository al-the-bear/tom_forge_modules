/// The bottom panel's Problems tab (D4 §2.11): Tom Forge's
/// `ForgeProblemsView` over the loaded set's findings
/// ([WebworkAppState.problemDiagnostics]), grouped by document or file and
/// then by source, each group collapsible (a burst starts folded),
/// filterable by severity, source and text — each area keeping its own
/// filter ([WebworkAppState.problemFilterOf]) — with Webwork's jump to what
/// each is about ([webworkJumpToProblem]).
library;

import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart'
    show ForgeProblemsView;

import '../notifications/notification_sources.dart' show webworkPlaceName;
import '../shell/app_state.dart';
import 'problem_diagnostics.dart';

/// The Problems tab's id in the bottom panel.
const webworkProblemsTabId = 'problems';

/// A group with more findings than this starts folded: a burst (a document
/// with 200 broken references after a sync) is one line until it is opened.
const webworkProblemsBurst = 20;

/// The scope the view reads its own words and grades under: its package's,
/// where every Webwork root mounts it.
final ForgeTextScope webworkProblemsViewTexts = ForgeTextScope.library(
  'tom_forge_problems_view',
);

/// Area [areaId]'s Problems view over [app]'s findings: a row opens its
/// section, cell, script line or todo; a group is named by its document or
/// file; a row shows its headline, cell and line.
ForgeProblemsView webworkProblemsView(WebworkAppState app, String areaId) {
  final diagnostics = app.problemDiagnostics;
  return ForgeProblemsView(
    diagnosticManager: app.problemDiagnosticManager,
    onOpen: (diagnostic) {
      final problem = diagnostics.problemOf(diagnostic);
      if (problem != null) webworkJumpToProblem(app, problem);
    },
    filter: app.problemFilterOf(areaId),
    groupName: (uri) {
      final owner = diagnostics.ownerOf(uri);
      return owner == null ? uri.toString() : webworkPlaceName(owner);
    },
    positionOf: (diagnostic) {
      final problem = diagnostics.problemOf(diagnostic);
      return problem == null ? null : webworkProblemPlace(problem);
    },
    collapseThreshold: webworkProblemsBurst,
    textScope: webworkProblemsViewTexts,
  );
}
