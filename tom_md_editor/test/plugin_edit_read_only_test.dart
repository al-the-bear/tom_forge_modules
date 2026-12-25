// A content plugin's preview offers its edit only in an editor that can be
// edited: the preview panel hands the plugin no edit callback while the
// editor is read-only (MdEditorSettings.readOnly), and the table preview
// then draws no edit button.
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

const _doc = '''# Tables

| Name | Value |
| ---- | ----- |
| alpha | one |
''';

Future<void> _pumpAndHoverTable(
  WidgetTester tester, {
  required bool readOnly,
}) async {
  final controller = MdEditorController(initialMarkdown: _doc);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 1000,
          height: 800,
          child: MdEditor(
            controller: controller,
            settings: MdEditorSettings(
              showTree: false,
              autoHideEditor: false,
              readOnly: readOnly,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(find.text('alpha').last));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an editable editor\'s table preview offers its edit button', (
    tester,
  ) async {
    await _pumpAndHoverTable(tester, readOnly: false);
    expect(find.byTooltip('Edit table'), findsOneWidget);
  });

  testWidgets('a read-only editor\'s table preview draws no edit button', (
    tester,
  ) async {
    await _pumpAndHoverTable(tester, readOnly: true);
    expect(find.text('alpha'), findsWidgets);
    expect(find.byTooltip('Edit table'), findsNothing);
  });
}
