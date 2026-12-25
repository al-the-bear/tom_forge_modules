// The Mermaid preview offers its edit only in an editor that can be edited:
// the preview panel hands the plugin no edit callback while the editor is
// read-only (MdEditorSettings.readOnly), and the preview draws no edit
// button.
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_md_mermaid/tom_md_mermaid.dart';

const _doc = '''# Diagram

```mermaid
flowchart LR
  A --> B
```
''';

Future<void> _pumpAndHover(
  WidgetTester tester, {
  required bool readOnly,
}) async {
  final controller = MdEditorController()..replaceContent(_doc);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MdPreviewPanel(
          controller: controller,
          theme: MdEditorTheme.light(),
          settings: MdEditorSettings.standard().copyWith(readOnly: readOnly),
          plugins: [mdMermaidPlugin()],
        ),
      ),
    ),
  );
  await tester.pump();
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(find.text('mermaid').first));
  await tester.pump();
}

void main() {
  testWidgets('an editable editor\'s diagram preview offers its edit button', (
    tester,
  ) async {
    await _pumpAndHover(tester, readOnly: false);
    expect(find.byTooltip('Edit diagram'), findsOneWidget);
  });

  testWidgets('a read-only editor\'s diagram preview draws no edit button', (
    tester,
  ) async {
    await _pumpAndHover(tester, readOnly: true);
    expect(find.text('mermaid'), findsWidgets);
    expect(find.byTooltip('Edit diagram'), findsNothing);
  });
}
