/// The summary-backed editors make the Dart editor inside them in the scope
/// they were constructed in, so it reads `tom_dart_editor`'s words where the
/// host mounted them (the workspace guideline `i18n.md`).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_dart_analysis/tom_dart_analysis.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  testWidgets(
      'constructed under a host\'s scope, the inner Dart editor '
      'reads its words there', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Mounted only under the host's scope: the words can come from nowhere
    // else.
    PackageTexts.load('tom_dart_editor', packageRoot: '../tom_dart_editor')
        .install('host.tom_dart_editor');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: runInScopePath(
            'host.tom_dart_editor',
            () => SimpleSummaryBackedDartCodeEditor(
              initialCode: 'void main() {}',
              scope: 'does-not-exist',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Auto-complete'), findsOneWidget);
  });
}
