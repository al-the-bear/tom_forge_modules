/// The Markdown editor while the user's authorization lets them only read
/// it (`ForgeEditor.authorizationReadOnly`, Forge's guideline
/// ui_authorization.md, "Read-only editors"): typing, the tool bar, the
/// editor's keys, its actions and the text editor API change nothing, the
/// changing actions and the tool bar are shown greyed out as not permitted;
/// the preview, copying and finding work; editing works again once the
/// grade is lifted.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeKitActionBar;
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The kind as an application makes it: in the package's scope.
ForgeKitFileKind _kind() =>
    runInScopePath('tom_forge_md_editor', forgeMarkdownFileKind);

/// Presses [key] with the platform's primary modifier.
Future<void> _pressPrimary(WidgetTester tester, LogicalKeyboardKey key) async {
  final modifier = ForgeShortcutKey.primaryIsMeta
      ? LogicalKeyboardKey.metaLeft
      : LogicalKeyboardKey.controlLeft;
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

/// The source pane's text field.
Finder get _source => find.descendant(
  of: find.byType(MdRawTextEditor),
  matching: find.byType(TextField),
);

/// The tool bar's buttons that change the document, by their tooltips.
const _formatting = [
  'Undo',
  'Redo',
  'Bold',
  'Italic',
  'Strikethrough',
  'Inline Code',
  'Link',
  'Image',
  'Heading Level',
  'Bullet List',
  'Numbered List',
  'Task List',
  'Code Block',
  'Table',
  'Horizontal Rule',
  'Add Section',
];

void main() {
  testWidgets('MRO-1: while authorization lets the user only read, no typing, '
      'tool bar button, key, action or edit of the API changes the document '
      'and the changing actions are shown not permitted; the preview, copy '
      'and find work; editing works again once the grade is lifted', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String?;
          case 'Clipboard.getData':
            return <String, Object?>{'text': clipboard};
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
    const undo = StandardEditingActions.undoActionId;
    const redo = StandardEditingActions.redoActionId;
    const save = StandardEditingActions.saveActionId;
    const copy = StandardEditingActions.copyActionId;

    // Room for the tool bar, the tree, the preview and the source pane.
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    bed.shell.setEditorSpecificConfig('md', {'showToolbar': true});
    await bed.write('/a.md', utf8.encode('# Title\n\nfirst\n'));
    final editor = bed.open<ForgeMarkdownFileEditor>(_kind(), '/a.md');
    bed.showEditor(editor);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ForgeKitActionBar(
                api: bed.shell,
                model: ForgeActionBarModel.of(const [undo, redo]),
              ),
              Expanded(child: Builder(builder: editor.buildMain)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A history both ways and a change to save: an undo, a redo and a save
    // would each change the document or the file.
    editor.controller.applyEdit('# Title\n\nfirst\nsecond\n');
    editor.controller.applyEdit('# Title\n\nfirst\nsecond\nthird\n');
    editor.controller.undo();
    await tester.pumpAndSettle();
    const text = '# Title\n\nfirst\nsecond\n';
    expect(editor.controller.markdown, text);
    expect(editor.controller.canUndo && editor.controller.canRedo, isTrue);
    expect(editor.isActionEnabled(save), isTrue);

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(tester.widget<TextField>(_source).readOnly, isTrue);

    // Typing and the source's own keys.
    await tester.enterText(_source, 'typed');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(editor.controller.markdown, text, reason: 'typing');
    clipboard = 'pasted';
    await tester.tap(_source);
    await tester.pumpAndSettle();
    await _pressPrimary(tester, LogicalKeyboardKey.keyV);
    expect(editor.controller.markdown, text, reason: 'paste');
    await _pressPrimary(tester, LogicalKeyboardKey.keyZ);
    expect(editor.controller.markdown, text, reason: 'the undo key');

    // The tool bar: every button that changes the document is greyed out
    // with the not-permitted tooltip, and tapping one changes nothing.
    final notPermitted = forgeNotPermittedTooltip();
    final tooltips = tester
        .widgetList<Tooltip>(find.byType(Tooltip))
        .map((t) => t.message)
        .toList();
    for (final label in _formatting) {
      expect(tooltips, isNot(contains(label)), reason: label);
    }
    expect(
      tooltips.where((m) => m == notPermitted),
      hasLength(_formatting.length + 4),
      reason:
          'the tool bar, the source pane\'s and the action bar\'s undo '
          'and redo',
    );
    for (final button in find.byTooltip(notPermitted).evaluate().toList()) {
      await tester.tap(find.byWidget(button.widget), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(editor.controller.markdown, text, reason: 'the tool bar');
    expect(find.byType(PopupMenuItem<int>), findsNothing);

    // The changing actions: refused, through the editor and the
    // application, and shown greyed out as not permitted.
    for (final id in [undo, redo, save]) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
      expect(bed.shell.executeAction(id), isFalse, reason: id);
    }
    await tester.pumpAndSettle();
    for (final id in [undo, redo]) {
      final state = ForgeActionState.of(bed.shell, id)!;
      expect(state.notPermitted, isTrue, reason: id);
      expect(state.enabled, isFalse, reason: id);
    }
    expect(editor.controller.markdown, text, reason: 'the actions');
    expect(utf8.decode(await bed.read('/a.md')), '# Title\n\nfirst\n');

    // The editor's API edits.
    editor.insertText('x');
    editor.replaceRange(
      const ForgeTextRange(
        start: ForgeTextPosition(line: 2, column: 0),
        end: ForgeTextPosition(line: 2, column: 5),
      ),
      'other',
    );
    editor.deleteRange(
      const ForgeTextRange(
        start: ForgeTextPosition(line: 0, column: 0),
        end: ForgeTextPosition(line: 0, column: 2),
      ),
    );
    expect(editor.replaceAll('first', 'last'), 0);
    await tester.pumpAndSettle();
    expect(editor.controller.markdown, text, reason: 'the API');

    // The preview shows the document.
    expect(find.text('Title', findRichText: true), findsWidgets);
    expect(find.textContaining('second', findRichText: true), findsWidgets);

    // Selecting and copying.
    final field = tester.widget<TextField>(_source);
    field.controller!.selection = const TextSelection(
      baseOffset: 2,
      extentOffset: 7,
    );
    await tester.pumpAndSettle();
    await _pressPrimary(tester, LogicalKeyboardKey.keyC);
    expect(clipboard, 'Title', reason: 'copy');
    await _pressPrimary(tester, LogicalKeyboardKey.keyX);
    expect(editor.controller.markdown, text, reason: 'cut');
    editor.setSelection(
      const ForgeTextRange(
        start: ForgeTextPosition(line: 2, column: 0),
        end: ForgeTextPosition(line: 2, column: 5),
      ),
    );
    await tester.pumpAndSettle();
    expect(editor.selectedText, 'first');
    expect(editor.isActionEnabled(copy), isTrue);

    // Finding: the editor's search panel opens and finds, without replace.
    expect(editor.findAll('second'), hasLength(1));
    expect(editor.executeAction(MdEditorActions.searchActionId), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(MdSearchPanel), findsOneWidget);
    expect(
      tester.widget<MdSearchPanel>(find.byType(MdSearchPanel)).showReplace,
      isFalse,
    );
    editor.controller.search('second');
    await tester.pumpAndSettle();
    expect(editor.controller.searchResults, hasLength(1));
    expect(editor.controller.markdown, text);

    // The grade lifted: editing works again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.stateSnapshot.isEditable, isTrue);
    expect(tester.widget<TextField>(_source).readOnly, isFalse);
    expect(ForgeActionState.of(bed.shell, undo)!.notPermitted, isFalse);
    expect(find.byTooltip(notPermitted), findsNothing);
    expect(find.byTooltip('Bold'), findsOneWidget);
    expect(editor.isActionEnabled(redo), isTrue);
    expect(editor.executeAction(redo), isTrue);
    await tester.pumpAndSettle();
    expect(editor.controller.markdown, '# Title\n\nfirst\nsecond\nthird\n');
    await tester.enterText(_source, '# Edited\n');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(editor.controller.markdown, '# Edited\n');
    expect(editor.isActionEnabled(save), isTrue);
    await tester.pump(const Duration(seconds: 2));
  });
}
