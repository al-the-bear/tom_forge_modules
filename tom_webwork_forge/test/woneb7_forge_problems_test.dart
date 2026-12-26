/// 06_woneb7: the hosted Webwork's Problems in Forge's Problems view (D4
/// §2.11, D12 §6): mirrored as analysis diagnostics under each document's
/// URI, and gone from Forge's view when they are gone from the list.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';

void main() {
  testWidgets('FP1: mirrored per owner as analysis diagnostics, removed with '
      'their causes', (tester) async {
    final manager = DefaultDiagnosticManager();
    final problems = WebworkProblems();
    final bridge = WebworkForgeProblems(
      manager.createCollection('webwork.problems'),
      problems,
      resolve: (text) => text.resolve(),
    );
    addTearDown(() {
      bridge.dispose();
      problems.dispose();
      manager.dispose();
    });

    problems.set('/docs/a.webwork', WebworkProblemSource.scripts, const [
      WebworkProblem(
        source: WebworkProblemSource.scripts,
        severity: WebworkProblemSeverity.error,
        message: ForgeText.literal('Line 3: boom'),
        anchor: WebworkProblemAnchor(
          documentLocator: '/docs/a.webwork',
          sectionId: 's1',
          line: 3,
          column: 2,
        ),
        headline: 'Report',
      ),
    ]);
    // Forge's manager refreshes its list on a short timer.
    await tester.pump(const Duration(seconds: 1));
    final shown = manager.all.single;
    expect(shown.uri, Uri.file('/docs/a.webwork'));
    expect(shown.category, DiagnosticCategory.analysis);
    expect(shown.severity, ForgeSeverity.error);
    expect(shown.message, 'Line 3: boom (Report)');
    expect(shown.range.start.line, 2);
    expect(shown.range.start.column, 1);
    expect(shown.code, 'scripts');

    problems.set('/docs/a.webwork', WebworkProblemSource.scripts, const []);
    await tester.pump(const Duration(seconds: 1));
    expect(manager.all, isEmpty);
  });
}
