/// ForgeYamlEditor while authorization lets the user only read it
/// (`authorizationReadOnly`): typing, the switches, the node actions, the
/// context menu, drag and drop, the keys and the actions leave the document
/// as it is and the changing ones are shown not permitted; expanding,
/// collapsing, copying and finding work; editing works again once the grade
/// is lifted. Run on the file editor (the kind's), which extends it.
library;

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeKitActionBar;
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_yaml_editor/tom_yaml_editor.dart'
    show YamlEditorActions, kYamlEditorDebug;

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;

/// Every action of the editor that changes or saves the document.
const _changingActions = [
  _undo,
  _redo,
  StandardEditingActions.saveActionId,
  YamlEditorActions.addKeyActionId,
  YamlEditorActions.removeKeyActionId,
];

const _yaml =
    'name: demo\n'
    'enabled: true\n'
    'items:\n'
    '  - one\n'
    '  - two\n'
    'nested:\n'
    '  key: value\n';

/// Presses [shortcut] in the focused field.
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

/// The tree's value field showing [text].
Finder _valueField(String text) => find.byWidgetPredicate(
  (w) => w is EditableText && w.controller.text == text,
);

/// Opens the context menu of the row whose key is [key].
Future<void> _openMenu(WidgetTester tester, String key) async {
  await tester.tap(find.text('$key:').first, buttons: kSecondaryButton);
  await tester.pumpAndSettle();
}

/// Whether the menu item labelled [label] may be chosen.
bool _menuItemEnabled(WidgetTester tester, String label) => tester
    .widget<PopupMenuItem<Object?>>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
      ),
    )
    .enabled;

/// The node action buttons that say the user may not change the document.
Iterable<ActionButton> _notPermittedButtons(WidgetTester tester) => tester
    .widgetList<ActionButton>(find.byType(ActionButton))
    .where((b) => b.tooltip == forgeNotPermittedTooltip());

/// The node action buttons whose tooltip is [tooltip].
Iterable<ActionButton> _buttons(WidgetTester tester, String tooltip) => tester
    .widgetList<ActionButton>(find.byType(ActionButton))
    .where((b) => b.tooltip == tooltip);

void main() {
  setUp(() => kYamlEditorDebug = false);

  testWidgets('YRO-1: while authorizationReadOnly is set typing, the '
      'switches, the node actions, the context menu, drag and drop, the keys '
      'and the actions leave the document as it is and the changing ones are '
      'shown not permitted; expanding, collapsing, copying and finding work; '
      'editing works again once the grade is lifted', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String?;
          case 'Clipboard.getData':
            return <String, Object?>{'text': 'pasted: 1'};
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
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    await bed.write('/c.yaml', utf8.encode(_yaml));
    final editor = bed.open<ForgeYamlFileEditor>(
      runInScopePath('tom_forge_yaml_editor', forgeYamlFileKind),
      '/c.yaml',
    );
    bed.showEditor(editor);
    final controller = editor.controller;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ForgeKitActionBar(
                api: bed.shell,
                model: ForgeActionBarModel.of(const [_undo, _redo]),
              ),
              Expanded(child: Builder(builder: editor.buildMain)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A history to undo and redo: two edits, the second one undone.
    controller.setValue(['nested', 'key'], 'v2');
    controller.setValue(['name'], 'renamed');
    await tester.pumpAndSettle();
    expect(editor.executeAction(_undo), isTrue);
    await tester.pumpAndSettle();
    final doc = controller.sourceText;
    expect(doc, contains('name: demo'));
    expect(doc, contains('key: v2'));
    expect(controller.canRedo, isTrue);
    expect(find.byWidgetPredicate((w) => w is Draggable), findsWidgets);

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(editor.stateSnapshot.canUndo, isFalse);
    expect(editor.stateSnapshot.canRedo, isFalse);

    // Typing into a value, and its undo key.
    final nameField = _valueField('demo');
    expect(tester.widget<EditableText>(nameField).readOnly, isTrue);
    await tester.enterText(nameField, 'typed');
    await tester.pump();
    expect(controller.sourceText, doc);
    await tester.tap(nameField);
    await tester.pump();
    await _press(tester, StandardEditingActions.undoShortcut);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);

    // The switch of a boolean value.
    await tester.tap(find.byType(Switch), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);

    // Drag and drop: nothing can be dragged.
    expect(find.byWidgetPredicate((w) => w is Draggable), findsNothing);

    // The node actions are greyed out, saying why; tapping them does
    // nothing. The inspector stays.
    final locked = _notPermittedButtons(tester).toList();
    expect(locked, isNotEmpty);
    expect(locked.every((b) => b.onPressed == null), isTrue);
    expect(_buttons(tester, 'Remove'), isEmpty);
    expect(_buttons(tester, 'Add key'), isEmpty);
    expect(
      _buttons(tester, 'Edit as YAML').every((b) => b.onPressed != null),
      isTrue,
    );
    final lockedFinder = find.byWidgetPredicate(
      (w) => w is ActionButton && w.tooltip == forgeNotPermittedTooltip(),
    );
    for (var i = 0; i < locked.length; i++) {
      await tester.tap(lockedFinder.at(i), warnIfMissed: false);
      // Apart, so two taps on one row are no double tap (which toggles it).
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(lockedFinder, findsNWidgets(locked.length));
    }
    expect(controller.sourceText, doc);

    // The context menu: its changing items are disabled, saying why;
    // collapsing and expanding work.
    await _openMenu(tester, 'nested');
    for (final label in const [
      'Insert key above',
      'Insert key below',
      'Add key',
      'Remove',
    ]) {
      expect(_menuItemEnabled(tester, label), isFalse, reason: label);
    }
    expect(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is PopupMenuItem),
        matching: find.byTooltip(forgeNotPermittedTooltip()),
      ),
      findsWidgets,
    );
    await tester.tap(find.text('Remove'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);
    expect(_menuItemEnabled(tester, 'Collapse'), isTrue);
    expect(find.text('key:'), findsOneWidget);
    await tester.tap(find.text('Collapse'));
    await tester.pumpAndSettle();
    expect(find.text('key:'), findsNothing);
    await _openMenu(tester, 'nested');
    await tester.tap(find.text('Expand'));
    await tester.pumpAndSettle();
    expect(find.text('key:'), findsOneWidget);

    // A list item's menu.
    await _openMenu(tester, 'items');
    await tester.tap(find.text('Collapse'));
    await tester.pumpAndSettle();
    expect(_valueField('one'), findsNothing);
    await _openMenu(tester, 'items');
    await tester.tap(find.text('Expand'));
    await tester.pumpAndSettle();
    // The row's own area (the value field has a menu of its own).
    final itemRow = tester.getRect(
      find
          .ancestor(
            of: _valueField('one'),
            matching: find.byWidgetPredicate(
              (w) => w is GestureDetector && w.onSecondaryTapUp != null,
            ),
          )
          .first,
    );
    await tester.tapAt(
      Offset(itemRow.left + 2, itemRow.center.dy),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    for (final label in const ['Move down', 'Insert above', 'Remove']) {
      expect(_menuItemEnabled(tester, label), isFalse, reason: label);
    }
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);

    // Every changing action, from the editor and from the application;
    // the action bar shows undo and redo not permitted.
    for (final id in _changingActions) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
      expect(bed.shell.isActionEnabled(id), isFalse, reason: id);
      expect(bed.shell.executeAction(id), isFalse, reason: id);
    }
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);
    for (final id in const [_undo, _redo]) {
      expect(ForgeActionState.of(bed.shell, id)!.notPermitted, isTrue);
    }
    expect(
      find.descendant(
        of: find.byType(ForgeKitActionBar),
        matching: find.byTooltip(forgeNotPermittedTooltip()),
      ),
      findsNWidgets(2),
    );

    // The source: no typing, no paste, no undo key; copy and find work.
    await tester.tap(find.byTooltip('Switch to text mode'));
    await tester.pumpAndSettle();
    expect(controller.textMode, isTrue);
    final source = find.descendant(
      of: find.byKey(const Key('tom-text-source')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(source).readOnly, isTrue);
    await tester.enterText(source, 'typed: 1');
    await tester.pump();
    expect(controller.sourceText, doc);
    await tester.tap(source);
    await tester.pump();
    await _press(tester, StandardEditingActions.selectAllShortcut);
    await _press(tester, StandardEditingActions.copyShortcut);
    expect(clipboard, doc);
    await _press(tester, StandardEditingActions.pasteShortcut);
    await _press(tester, StandardEditingActions.undoShortcut);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);
    await _press(
      tester,
      ForgeShortcutKey(key: LogicalKeyboardKey.keyF, primaryModifier: true),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('tom-text-search'));
    expect(search, findsOneWidget);
    await tester.enterText(search, 'demo');
    await tester.pumpAndSettle();
    // The count is a Tom component now; its Text is below the key.
    String? count() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('tom-text-search-count')),
            matching: find.byType(Text),
          ),
        )
        .data;
    expect(count(), '0 of 1');
    await tester.tap(find.byKey(const Key('tom-text-search-next')));
    await tester.pumpAndSettle();
    expect(count(), '1 of 1');
    expect(controller.sourceText, doc);
    await tester.tap(find.byTooltip('Switch to tree mode'));
    await tester.pumpAndSettle();
    expect(controller.textMode, isFalse);

    // The grade lifted: editing works again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.stateSnapshot.isEditable, isTrue);
    for (final id in const [_undo, _redo]) {
      expect(ForgeActionState.of(bed.shell, id)!.notPermitted, isFalse);
    }
    expect(_notPermittedButtons(tester), isEmpty);
    expect(_buttons(tester, 'Remove'), isNotEmpty);
    expect(
      _buttons(tester, 'Remove').every((b) => b.onPressed != null),
      isTrue,
    );
    expect(find.byWidgetPredicate((w) => w is Draggable), findsWidgets);
    expect(bed.shell.isActionEnabled(_redo), isTrue);
    expect(editor.executeAction(_redo), isTrue);
    await tester.pumpAndSettle();
    expect(controller.sourceText, contains('name: renamed'));
    expect(editor.executeAction(_undo), isTrue);
    await tester.pumpAndSettle();
    expect(controller.sourceText, doc);
    await _openMenu(tester, 'nested');
    expect(_menuItemEnabled(tester, 'Remove'), isTrue);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(controller.sourceText, isNot(contains('nested')));
    await tester.enterText(_valueField('demo'), 'typed');
    await tester.pumpAndSettle();
    expect(controller.sourceText, contains('name: typed'));
    expect(editor.isActionEnabled(StandardEditingActions.saveActionId), isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
