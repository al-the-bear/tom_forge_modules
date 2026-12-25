// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'package:tom_specs_document_editor_example/main.dart';

void main() {
  testWidgets('EX-1: the bundled model loads; the navigator lists its roots '
      'and the pane renders the first', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The texts the example assembled (`buildkit :tom-resources`).
    await tester.runAsync(installExampleTexts);
    final model = (await tester.runAsync(loadSpecModelFromAsset))!;
    final controller = TomScope.withScope(
      'tom_specs_document_editor',
      () => SpecDocumentController(
        modelFuture: Future.value(model),
        review: ReviewStore.inDocument(),
      ),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(SpecsDocumentEditorExample(controller: controller));
    await tester.pumpAndSettle();
    expect(find.byType(RootNavigatorList), findsOneWidget);
    expect(find.byType(SpecDocumentPane), findsOneWidget);
    expect(model.roots, isNotEmpty);
    expect(find.text('Export md'), findsOneWidget);
  });
}
