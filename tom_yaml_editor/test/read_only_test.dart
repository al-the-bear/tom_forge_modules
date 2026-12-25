/// The YAML editor read-only: its history keys change nothing, nothing can
/// be dragged, expanding and collapsing and the inspector stay; the node
/// actions and context menu items that change the document are hidden, or
/// shown disabled with `readOnlyTooltip` when one is given.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_yaml_editor/tom_yaml_editor.dart';

const _yaml = 'name: demo\nnested:\n  key: value\n  other: 2\n';
const _why = 'You may not change this';

/// Builds the editor over [controller], read-only with [tooltip].
Future<void> _pump(
  WidgetTester tester,
  YamlEditorController controller, {
  String? tooltip,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: YamlSchemaEditor(
          controller: controller,
          readOnly: true,
          readOnlyTooltip: tooltip,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A controller with an edit to undo.
YamlEditorController _edited() {
  final controller = YamlEditorController(initialYaml: _yaml);
  controller.setValue(['name'], 'renamed');
  return controller;
}

/// Presses the undo key in the focused value field.
Future<void> _pressUndo(WidgetTester tester) async {
  final primary = ForgeShortcutKey.primaryIsMeta
      ? LogicalKeyboardKey.metaLeft
      : LogicalKeyboardKey.controlLeft;
  await tester.sendKeyDownEvent(primary);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
  await tester.sendKeyUpEvent(primary);
  await tester.pumpAndSettle();
}

Iterable<ActionButton> _buttons(WidgetTester tester, String tooltip) => tester
    .widgetList<ActionButton>(find.byType(ActionButton))
    .where((b) => b.tooltip == tooltip);

PopupMenuItem<Object?> _menuItem(WidgetTester tester, String label) =>
    tester.widget<PopupMenuItem<Object?>>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    );

void main() {
  setUp(() => kYamlEditorDebug = false);

  testWidgets(
      'YRO-W1: read-only without a tooltip: the history keys change '
      'nothing, nothing can be dragged, the changing node actions and menu '
      'items are hidden; collapsing and the inspector stay', (tester) async {
    final controller = _edited();
    addTearDown(controller.dispose);
    final text = controller.sourceText;
    await _pump(tester, controller);

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == 'renamed',
      ),
    );
    await tester.pump();
    await _pressUndo(tester);
    expect(controller.sourceText, text);
    expect(controller.canUndo, isTrue);

    expect(find.byWidgetPredicate((w) => w is Draggable), findsNothing);
    expect(_buttons(tester, 'Remove'), isEmpty);
    expect(_buttons(tester, 'Add key'), isEmpty);
    expect(_buttons(tester, 'Edit as YAML'), isNotEmpty);

    await tester.tap(find.text('nested:'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Remove'), findsNothing);
    expect(find.text('Insert key above'), findsNothing);
    expect(find.text('Edit as YAML'), findsOneWidget);
    await tester.tap(find.text('Collapse'));
    await tester.pumpAndSettle();
    expect(find.text('key:'), findsNothing);
    expect(controller.sourceText, text);
  });

  testWidgets(
      'YRO-W2: read-only with a tooltip: the changing node actions '
      'and menu items are shown disabled, saying why', (tester) async {
    final controller = _edited();
    addTearDown(controller.dispose);
    final text = controller.sourceText;
    await _pump(tester, controller, tooltip: _why);

    final locked = _buttons(tester, _why).toList();
    expect(locked, isNotEmpty);
    expect(locked.every((b) => b.onPressed == null), isTrue);
    expect(_buttons(tester, 'Remove'), isEmpty);
    expect(
      _buttons(tester, 'Edit as YAML').every((b) => b.onPressed != null),
      isTrue,
    );

    await tester.tap(find.text('key:'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    for (final label in const [
      'Move up',
      'Move down',
      'Insert key above',
      'Insert key below',
      'Remove',
    ]) {
      expect(_menuItem(tester, label).enabled, isFalse, reason: label);
    }
    // Every disabled item says why; the others do not.
    final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
    for (final item in tester.widgetList<PopupMenuItem<Object?>>(items)) {
      final says = find.descendant(
        of: find.byWidget(item),
        matching: find.byTooltip(_why),
      );
      expect(says, item.enabled ? findsNothing : findsWidgets);
    }
    await tester.tap(find.text('Remove'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.sourceText, text);
  });
}
