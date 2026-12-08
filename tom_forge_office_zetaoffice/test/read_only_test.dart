/// The ZetaOffice editor while the user's authorization grades it `read`
/// (`ForgeEditor.authorizationReadOnly`, Forge's page
/// `_agent_guidelines/ui_authorization.md`, *Read-only editors*): the
/// document is loaded read-only in ZetaOffice, save, undo and redo are
/// refused, the title extension says so; a document with unsaved changes
/// keeps them and saves them once the grade ends; afterwards it is editable
/// again.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_office_zetaoffice/tom_forge_office_zetaoffice.dart';
import 'package:tom_forge_office_zetaoffice_testing/tom_forge_office_zetaoffice_testing.dart';
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';

const _save = StandardEditingActions.saveActionId;
const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;

void main() {
  testWidgets('FZO-RO-1: a document opened with authorizationReadOnly set is '
      'loaded read-only and refuses save, undo and redo; editable again '
      'once the value is false', (tester) async {
    final w = ForgeZetaOfficeWorkspace();
    final a = await w.add('/docs/a.docx', 'original');
    w.module.editorChoicesFor(a).single.open(a);
    final editor = w.editorOf(a)! as ForgeZetaOfficeEditor;
    // As the host does when it shows an editor the user may only read.
    editor.authorizationReadOnly.value = true;
    await w.show(tester, editor);

    final page = w.pages.single;
    expect(page.loaded.single.queryParameters['readOnly'], '1');
    expect(page.readOnly, isTrue, reason: 'ZetaOffice loaded it read-only');
    expect(editor.controller.state, TomZetaOfficeState.open);
    expect(editor.controller.isLoadedReadOnly, isTrue);
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(editor.titleExtension.value, 'ZetaOffice, read-only');
    for (final id in [_save, _undo, _redo]) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
    }
    expect(saveOwnedEditor(editor), isFalse);
    page.edit(' typed');
    await tester.pumpAndSettle();
    expect(page.text, 'doc', reason: 'ZetaOffice refuses the edit');
    expect(editor.isDirty.value, isFalse);
    expect(page.calls, isNot(contains('save')));
    expect(await w.text('/docs/a.docx'), 'original');

    // The grade ends: the document is loaded for editing again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(page.calls, contains('setReadOnly(false)'));
    expect(page.readOnly, isFalse);
    expect(editor.controller.isLoadedReadOnly, isFalse);
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.titleExtension.value, 'ZetaOffice');
    expect(editor.isActionEnabled(_save), isTrue);
    page.edit(' typed');
    await tester.pumpAndSettle();
    expect(editor.isDirty.value, isTrue);
    expect(saveOwnedEditor(editor), isTrue);
    await tester.pumpAndSettle();
    expect(await w.text('/docs/a.docx'), 'doc typed');
    await w.close(tester);
  });

  testWidgets('FZO-RO-2: a document with unsaved changes that turns '
      'read-only is loaded read-only with them, is not saved while the grade '
      'lasts, and saves them once it ends', (tester) async {
    final w = ForgeZetaOfficeWorkspace();
    final a = await w.add('/docs/a.docx', 'original');
    w.module.editorChoicesFor(a).single.open(a);
    final editor = w.editorOf(a)! as ForgeZetaOfficeEditor;
    await w.show(tester, editor);
    final page = w.pages.single;
    page.edit(' mine');
    await tester.pumpAndSettle();
    expect(editor.isDirty.value, isTrue);

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(page.calls, contains('setReadOnly(true)'));
    expect(page.readOnly, isTrue);
    expect(page.text, 'doc mine', reason: 'the changes came along');
    expect(editor.isDirty.value, isTrue, reason: 'still unsaved');
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(saveOwnedEditor(editor), isFalse);
    page.edit(' more');
    await tester.pumpAndSettle();
    expect(page.text, 'doc mine');
    expect(await w.text('/docs/a.docx'), 'original');

    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(page.readOnly, isFalse);
    expect(editor.isDirty.value, isTrue);
    expect(saveOwnedEditor(editor), isTrue);
    await tester.pumpAndSettle();
    expect(await w.text('/docs/a.docx'), 'doc mine');
    expect(editor.isDirty.value, isFalse);
    await w.close(tester);
  });
}
