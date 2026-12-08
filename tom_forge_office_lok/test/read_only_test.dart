/// The LibreOfficeKit editor while the user's authorization grades it
/// `read` (`ForgeEditor.authorizationReadOnly`, Forge's page
/// `_agent_guidelines/ui_authorization.md`, *Read-only editors*): the
/// document opens read-only, keyboard input, cut, paste and save are
/// refused, copy works, the title extension reads `read-only`; when the
/// grade ends the document is loaded for editing again.
library;

import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_forge_office_lok_testing/tom_forge_office_lok_testing.dart';
import 'package:tom_office_editor/tom_office_editor.dart';

const _save = StandardEditingActions.saveActionId;
const _undo = StandardEditingActions.undoActionId;
const _copy = StandardEditingActions.copyActionId;
const _cut = StandardEditingActions.cutActionId;
const _paste = StandardEditingActions.pasteActionId;
const _textMime = 'text/plain;charset=utf-8';

void main() {
  testWidgets('FOFF-RO-1: while authorizationReadOnly is set the document '
      'opens read-only: typing, cut, paste and save are refused, copy works, '
      'the title extension reads read-only; afterwards editing works again', (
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
            return {'text': ' pasted'};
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

    final w = ForgeOfficeLokWorkspace();
    final a = await w.add('/docs/a.docx', 'original');
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgeOfficeEditor;
    // As the host does when it shows an editor the user may only read.
    editor.authorizationReadOnly.value = true;
    await w.show(tester, editor);

    final helper = w.helpers.single;
    expect(helper.sentOf<OfficeOpen>().single.readOnly, isTrue);
    expect(editor.controller.state, TomOfficeEditorState.open);
    expect(editor.controller.readOnlyReason, TomOfficeReadOnlyReason.host);
    expect(editor.titleExtension.value, 'read-only');
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    for (final id in [_save, _undo, _cut, _paste]) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
    }

    // Keyboard input: a key on the focused view, the input method's text,
    // a typed character.
    await tester.tap(find.byType(TomOfficeDocumentView));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    editor.controller.commitText(' typed');
    editor.controller.typeText('x');
    await tester.pump();
    expect(helper.text, 'doc', reason: 'the document is as it was');
    expect(helper.sentOf<OfficeKey>(), isEmpty);

    // A selection: copy works, cut, paste and save are refused.
    helper.callback('TEXT_SELECTION', '0, 0, 1440, 300');
    await tester.pump();
    expect(editor.isActionEnabled(_copy), isTrue);
    expect(editor.isActionEnabled(_cut), isFalse);
    expect(editor.executeAction(_copy), isTrue);
    await tester.pumpAndSettle();
    expect(clipboard, 'copied');
    expect(editor.executeAction(_cut), isFalse);
    expect(editor.executeAction(_paste), isFalse);
    expect(editor.executeAction(_save), isFalse);
    editor.controller.paste(_textMime, 'direct');
    await tester.pumpAndSettle();
    expect(
      helper.sentOf<OfficeUno>().map((u) => u.command),
      isNot(contains('.uno:Cut')),
    );
    expect(helper.sentOf<OfficePaste>(), isEmpty);
    expect(helper.sentOf<OfficeSave>(), isEmpty);
    expect(helper.saves, 0);
    expect(await w.text('/docs/a.docx'), 'original');

    // The grade ends: the document is loaded for editing again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(w.helpers, hasLength(2), reason: 'loaded again');
    final editable = w.helpers.last;
    expect(editable.sentOf<OfficeOpen>().single.readOnly, isFalse);
    expect(editor.controller.state, TomOfficeEditorState.open);
    expect(editor.titleExtension.value, isNull);
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.stateSnapshot.isEditable, isTrue);
    expect(editor.isActionEnabled(_paste), isTrue);

    await tester.tap(find.byType(TomOfficeDocumentView));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(editable.sentOf<OfficeKey>(), isNotEmpty, reason: 'keys reach it');
    editor.controller.commitText(' typed');
    await tester.pump();
    expect(editable.text, 'doc typed');
    expect(editor.isActionEnabled(_undo), isTrue);
    expect(editor.executeAction(_paste), isTrue);
    await tester.pumpAndSettle();
    expect(editable.sentOf<OfficePaste>().single.data, ' pasted');
    expect(editor.executeAction(_save), isTrue);
    await tester.pumpAndSettle();
    expect(editable.saves, 1);
    expect(await w.text('/docs/a.docx'), 'doc typed');
    await w.close(tester);
  });

  testWidgets('FOFF-RO-2: a document with unsaved changes when the grade '
      'starts stays loaded, held by the guards and LibreOffice\'s view set '
      'read-only: LibreOffice\'s dialogs are closed, dragging the selected '
      'text is dropped, find opens the find bar; afterwards the view is '
      'editable and dialogs and drags reach LibreOffice again', (tester) async {
    const down = OfficeMouseEventType.down;
    const move = OfficeMouseEventType.move;
    const up = OfficeMouseEventType.up;
    OfficeWindowOpened dialog(int id) => OfficeWindowOpened(
      windowId: id,
      kind: 'dialog',
      title: 'Find and Replace',
      width: 400,
      height: 200,
    );

    final w = ForgeOfficeLokWorkspace();
    final a = await w.add('/docs/a.docx', 'original');
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgeOfficeEditor;
    await w.show(tester, editor);
    final helper = w.helpers.single;
    final c = editor.controller;
    List<bool> viewReadOnly() => [
      for (final m in helper.sentOf<OfficeViewReadOnly>()) m.readOnly,
    ];
    void dragSelection() {
      c.mouse(down, 700, 150);
      c.mouse(move, 700, 3000);
      c.mouse(up, 700, 3000);
    }

    c.commitText(' typed');
    helper.emit(dialog(1));
    await tester.pumpAndSettle();
    expect(c.isDirty, isTrue);
    expect(c.windows, hasLength(1));

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(w.helpers, hasLength(1), reason: 'not reloaded: changes kept');
    expect(c.isGuardedReadOnly, isTrue);
    expect(viewReadOnly(), [true]);
    expect(editor.titleExtension.value, 'read-only');
    expect(helper.sentOf<OfficeWindowClose>().single.windowId, 1);
    expect(c.windows, isEmpty);

    // Dragging the selected text would move it: dropped.
    helper.callback('TEXT_SELECTION', '0, 0, 1440, 300');
    await tester.pump();
    final mice = helper.sentOf<OfficeMouse>().length;
    dragSelection();
    expect(helper.sentOf<OfficeMouse>(), hasLength(mice));

    // Find opens the editor's find bar, not Find & Replace.
    c.find();
    await tester.pump();
    expect(find.byKey(const ValueKey('office-find-bar')), findsOneWidget);
    expect(
      helper.sentOf<OfficeUno>().map((u) => u.command),
      isNot(contains('.uno:SearchDialog')),
    );
    c.closeFindBar();
    expect(helper.text, 'doc typed', reason: 'the document is as it was');

    // The grade ends: the same document, dialogs and drags reach it again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(w.helpers, hasLength(1));
    expect(c.isGuardedReadOnly, isFalse);
    expect(viewReadOnly(), [true, false]);
    expect(editor.titleExtension.value, isNull);
    dragSelection();
    expect(helper.sentOf<OfficeMouse>(), hasLength(mice + 3));
    helper.emit(dialog(2));
    await tester.pumpAndSettle();
    expect(helper.sentOf<OfficeWindowClose>(), hasLength(1));
    expect(c.windows.single.id, 2);
    // The notice that the dialogs were closed times out.
    await tester.pump(const Duration(seconds: 5));
    await w.close(tester);
  });
}
