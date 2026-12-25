/// DartCodeEditor with `readOnly` set: no key changes the code, an open
/// completion is closed and inserts nothing, and copying keeps working.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';

/// Every action of the editor that changes the code.
const _changingActions = {
  StandardEditingActions.undoActionId,
  StandardEditingActions.redoActionId,
  StandardEditingActions.cutActionId,
  StandardEditingActions.pasteActionId,
  StandardEditingActions.toggleCommentActionId,
  StandardEditingActions.deleteLineActionId,
  StandardEditingActions.duplicateLineActionId,
  StandardEditingActions.moveLineUpActionId,
  StandardEditingActions.moveLineDownActionId,
  DartEditorActions.triggerCompletionActionId,
};

/// Presses [shortcut] in the focused code field.
Future<void> _press(WidgetTester tester, ForgeShortcutKey shortcut) async {
  final modifiers = [
    if (shortcut.primaryModifier)
      ForgeShortcutKey.primaryIsMeta
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft,
    if (shortcut.control) LogicalKeyboardKey.controlLeft,
    if (shortcut.shift) LogicalKeyboardKey.shiftLeft,
    if (shortcut.alt) LogicalKeyboardKey.altLeft,
  ];
  for (final key in modifiers) {
    await tester.sendKeyDownEvent(key);
  }
  await tester.sendKeyEvent(shortcut.key);
  for (final key in modifiers.reversed) {
    await tester.sendKeyUpEvent(key);
  }
  await tester.pump();
}

void main() {
  late DartCodeController controller;
  String? clipboard;

  setUp(() {
    controller = DartCodeController(initialCode: 'var a = 1;\n');
    clipboard = null;
  });
  tearDown(() => controller.dispose());

  Future<void> mount(WidgetTester tester, {required bool readOnly}) async {
    tester.view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String?;
          case 'Clipboard.getData':
            return <String, Object?>{'text': 'pasted();'};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DartCodeEditor(
            controller: controller,
            readOnly: readOnly,
            onCompletionRequest: (code, offset, prefix) async => const [
              CompletionItem(
                label: 'printAll',
                kind: CompletionKind.function,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
      'DCE-RO-1: made read-only, an open completion closes and '
      'inserts nothing', (tester) async {
    await mount(tester, readOnly: false);
    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'var a = 1;\npri');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('printAll', findRichText: true), findsWidgets);

    await mount(tester, readOnly: true);
    await tester.pumpAndSettle();
    expect(find.text('printAll', findRichText: true), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(controller.userCode, 'var a = 1;\npri');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'DCE-RO-2: while read-only no key of a changing action changes '
      'the code; copy works', (tester) async {
    // A history to undo and redo.
    await mount(tester, readOnly: false);
    final field = find.byType(TextField);
    await tester.enterText(field, 'var a = 1;\nvar b = 2;');
    await tester.pump(const Duration(seconds: 2));
    await tester.enterText(field, 'var a = 1;\nvar b = 2;\nvar c = 3;');
    await tester.pump(const Duration(seconds: 2));
    controller.undo();
    await tester.pump();
    const code = 'var a = 1;\nvar b = 2;';
    expect(controller.userCode, code);
    expect(controller.canRedo, isTrue);

    await mount(tester, readOnly: true);
    await tester.tap(field);
    await tester.pump();
    await _press(tester, StandardEditingActions.selectAllShortcut);
    final shortcuts = [
      for (final d in [
        ...StandardEditingActions.descriptors,
        ...DartEditorActions.descriptors,
      ])
        if (_changingActions.contains(d.id) && d.suggestedShortcut != null)
          d.suggestedShortcut!,
    ];
    expect(shortcuts, hasLength(greaterThanOrEqualTo(9)));
    for (final shortcut in shortcuts) {
      await _press(tester, shortcut);
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.userCode, code, reason: '$shortcut');
    }
    expect(clipboard, isNull, reason: 'cut copies nothing while read-only');

    await _press(tester, StandardEditingActions.selectAllShortcut);
    await _press(tester, StandardEditingActions.copyShortcut);
    expect(clipboard, code);

    // Editable again: the undo key works.
    await mount(tester, readOnly: false);
    await tester.tap(field);
    await tester.pump();
    await _press(tester, StandardEditingActions.redoShortcut);
    expect(controller.userCode, '$code\nvar c = 3;');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
