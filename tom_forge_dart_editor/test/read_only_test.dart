/// ForgeDartEditor while authorization lets the user only read it
/// (`authorizationReadOnly`): nothing changes the code, the changing actions
/// are shown not permitted, reading keeps working, and editing works again
/// once the grade is lifted.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeKitActionBar;
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;
const _completion = DartEditorActions.triggerCompletionActionId;

/// Every action of the editor that changes the code.
const _changingActions = [
  _undo,
  _redo,
  StandardEditingActions.cutActionId,
  StandardEditingActions.pasteActionId,
  StandardEditingActions.toggleCommentActionId,
  StandardEditingActions.deleteLineActionId,
  StandardEditingActions.duplicateLineActionId,
  StandardEditingActions.moveLineUpActionId,
  StandardEditingActions.moveLineDownActionId,
  _completion,
];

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
  testWidgets('FDE-RO-1: while authorizationReadOnly is set no typing, key, '
      'action or edit of the API changes the code and the changing actions '
      'are shown not permitted; copy, find, the API reference and the '
      'diagnostics tooltip work; editing works again once the grade is '
      'lifted', (tester) async {
    String? clipboard;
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

    tester.view
      ..physicalSize = const Size(1600, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    final controller = DartCodeController(initialCode: 'var a = 1;\n');
    addTearDown(controller.dispose);
    final editor = ForgeDartEditor(
      controller: controller,
      module: bed.shellModule,
      api: bed.shell,
      errorsProvider: () => const [
        CodeError(
          message: 'Unused variable',
          line: 1,
          column: 4,
          offset: 4,
          length: 1,
          severity: 'WARNING',
          code: 'unused_local_variable',
        ),
      ],
    );
    addTearDown(editor.dispose);
    bed.showEditor(editor);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ForgeKitActionBar(
                api: bed.shell,
                model: ForgeActionBarModel.of(const [
                  _undo,
                  _redo,
                  _completion,
                ]),
              ),
              Expanded(child: Builder(builder: editor.buildMain)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);

    // A history to undo and redo: two typings, one of them undone.
    await tester.enterText(field, 'var a = 1;\nvar b = 2;');
    await tester.pump(const Duration(seconds: 2));
    await tester.enterText(field, 'var a = 1;\nvar b = 2;\nvar c = 3;');
    await tester.pump(const Duration(seconds: 2));
    expect(editor.executeAction(_undo), isTrue);
    await tester.pump();
    const code = 'var a = 1;\nvar b = 2;';
    expect(controller.userCode, code);
    expect(controller.canRedo, isTrue);

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(editor.stateSnapshot.canUndo, isFalse);
    expect(editor.stateSnapshot.canRedo, isFalse);
    expect(tester.widget<TextField>(field).readOnly, isTrue);

    // Typing.
    await tester.enterText(field, 'typed');
    await tester.pump();
    expect(controller.userCode, code);

    // The keys of every changing action, with the whole code selected.
    await tester.tap(field);
    await tester.pump();
    await _press(tester, StandardEditingActions.selectAllShortcut);
    final shortcuts = {
      for (final d in [
        ...StandardEditingActions.descriptors,
        ...DartEditorActions.descriptors,
      ])
        if (_changingActions.contains(d.id) && d.suggestedShortcut != null)
          d.id: d.suggestedShortcut!,
    };
    expect(shortcuts.keys, containsAll(<String>[_undo, _completion]));
    for (final shortcut in shortcuts.values) {
      await _press(tester, shortcut);
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.userCode, code, reason: '$shortcut');
    }

    // Every changing action, from the editor and from the application.
    for (final id in _changingActions) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
      expect(bed.shell.isActionEnabled(id), isFalse, reason: id);
      expect(bed.shell.executeAction(id), isFalse, reason: id);
    }
    expect(
      bed.shell.executeAction(StandardEditingActions.saveActionId),
      isFalse,
    );
    await tester.pumpAndSettle();
    expect(controller.userCode, code);

    // Shown greyed out as not permitted.
    for (final id in const [_undo, _redo, _completion]) {
      expect(ForgeActionState.of(bed.shell, id)!.notPermitted, isTrue);
    }
    final tooltips = tester
        .widgetList<Tooltip>(find.byType(Tooltip))
        .map((t) => t.message);
    expect(
      tooltips.where((m) => m == forgeNotPermittedTooltip()),
      hasLength(3),
    );

    // The API's edits.
    editor.insertText('x');
    editor.replaceRange(
      const ForgeTextRange(
        start: ForgeTextPosition(line: 0, column: 0),
        end: ForgeTextPosition(line: 0, column: 3),
      ),
      'final',
    );
    editor.deleteRange(
      const ForgeTextRange(
        start: ForgeTextPosition(line: 0, column: 0),
        end: ForgeTextPosition(line: 1, column: 0),
      ),
    );
    expect(editor.replaceAll('var', 'final'), 0);
    await tester.pump();
    expect(controller.userCode, code);

    // Reading: copy, find, the API reference, the diagnostics tooltip.
    await tester.tap(field);
    await tester.pump();
    await _press(tester, StandardEditingActions.selectAllShortcut);
    await _press(tester, StandardEditingActions.copyShortcut);
    expect(clipboard, code);
    expect(editor.findAll('var'), hasLength(2));
    editor.revealRange(editor.findAll('b').single);
    expect(
      editor.isActionEnabled(DartEditorActions.openReferenceActionId),
      isTrue,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('1').first));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Unused variable', findRichText: true),
      findsWidgets,
    );
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(controller.userCode, code);

    // The grade lifted: editing works again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(tester.widget<TextField>(field).readOnly, isFalse);
    for (final id in const [_undo, _redo, _completion]) {
      expect(ForgeActionState.of(bed.shell, id)!.notPermitted, isFalse);
    }
    expect(bed.shell.isActionEnabled(_completion), isTrue);
    expect(editor.isActionEnabled(_redo), isTrue);
    expect(editor.executeAction(_redo), isTrue);
    await tester.pump();
    expect(controller.userCode, '$code\nvar c = 3;');
    // The keys reach the code again: the undo key takes the redo back.
    await tester.tap(field);
    await tester.pump();
    await _press(tester, StandardEditingActions.undoShortcut);
    expect(controller.userCode, code);
    await tester.enterText(field, '$code\nvar d = 4;');
    await tester.pump(const Duration(seconds: 2));
    expect(controller.userCode, '$code\nvar d = 4;');
    expect(editor.replaceAll('var', 'final'), 3);
    expect(controller.userCode, 'final a = 1;\nfinal b = 2;\nfinal d = 4;');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
