// webwork 07_woneb12 — the content editors' Forge adapters in the light panel
// shell: a CSV file opens in the sheet editor and a vCard file in the
// contacts editor, from the explorer; an edit is undone by the shell, a
// second one saved into the shell's file system, and the file opened again
// in a new shell shows it. The picker offers each by content type, and a
// read grade opens the file read-only.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key;
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_lite_example/main.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';

import 'support/lite_steps.dart';

TomMemoryFileSystem _files() => TomMemoryFileSystem(
  seed: {
    for (final MapEntry(:key, :value) in sampleWorkspaceFiles.entries)
      '/workspace/$key': value,
  },
);

Future<LiteForgeShell> _shell(
  WidgetTester tester,
  TomMemoryFileSystem files,
) async {
  final lite = LiteForgeShell.compose(
    fileSystem: files,
    workspaceRoot: '/workspace',
    stateStore: ForgeMemoryStateStore(),
  );
  await tester.pumpWidget(LiteForgeApp(lite: lite));
  await tester.pumpAndSettle();
  return lite;
}

Future<void> _save(
  WidgetTester tester,
  LiteForgeShell lite,
  ForgeEditor editor,
) async {
  expect(lite.shell.executeAction('file.save'), isTrue);
  await pumpUntil(tester, () => !editor.isDirty.value, what: 'the save');
}

final _stock = Uri.file('/workspace/stock.csv');
final _people = Uri.file('/workspace/people.vcf');

void main() {
  testWidgets('LITE-3: a CSV file opens in the sheet editor; an edit undone, '
      'one saved and seen again in a new shell [1229]', (tester) async {
    await prepareSurface(tester);
    final files = _files();
    var lite = await _shell(tester, files);
    var editor = await openFromExplorer(tester, lite, _stock);
    expect(editor, isA<ForgeSheetEditor>());
    expect(forgeEditorTypeIdOf(editor), forgeSheetEditorTypeId);
    final sheet = editor as ForgeSheetEditor;
    final grid = tester.widget<TomSheetGrid>(
      find.byKey(const Key('forge-sheet-grid')),
    );

    final b2 = CellAddress.parse('B2');
    await grid.editor!.paste(SheetClip.fromText('7', at: b2), b2);
    await tester.pumpAndSettle();
    expect(sheet.isDirty.value, isTrue);
    expect(
      lite.shell.executeAction(StandardEditingActions.undoActionId),
      isTrue,
    );
    expect(sheet.isDirty.value, isFalse);

    await grid.editor!.paste(SheetClip.fromText('5', at: b2), b2);
    await tester.pumpAndSettle();
    await _save(tester, lite, sheet);
    expect(
      await files.readText(_stock),
      'Item,Qty,Price\r\nApples,5,0.5\r\nPears,2,=B3*0.4\r\n',
    );

    // Opened again in a new shell, the saved sheet is what it shows.
    lite = await _shell(tester, files);
    editor = await openFromExplorer(tester, lite, _stock);
    expect((editor as ForgeSheetEditor).sheet.cells[b2]!.value, 5);
    expect(editor.isDirty.value, isFalse);
  });

  testWidgets('LITE-4: a vCard file opens in the contacts editor; a contact '
      'edited and saved is seen again in a new shell [1229]', (tester) async {
    await prepareSurface(tester);
    final files = _files();
    var lite = await _shell(tester, files);
    var editor = await openFromExplorer(tester, lite, _people);
    expect(editor, isA<ForgeContactsEditor>());
    final contacts = editor as ForgeContactsEditor;
    final ada = contacts.contacts.single;

    contacts.edit(ada);
    contacts.finishEditing(ada.copyWith(fn: const ContactValue('Ada King')));
    await tester.pumpAndSettle();
    expect(
      lite.shell.executeAction(StandardEditingActions.undoActionId),
      isTrue,
    );
    expect(contacts.contacts.single.displayName, 'Ada Lovelace');

    contacts.edit(ada);
    contacts.finishEditing(ada.copyWith(fn: const ContactValue('Ada King')));
    await tester.pumpAndSettle();
    await _save(tester, lite, contacts);
    expect(await files.readText(_people), contains('FN:Ada King'));

    lite = await _shell(tester, files);
    editor = await openFromExplorer(tester, lite, _people);
    final reopened = (editor as ForgeContactsEditor).contacts.single;
    expect(reopened.displayName, 'Ada King');
    expect(reopened.email.single.value, 'ada@example.org');
  });

  testWidgets('LITE-5: the picker offers each by content type, and a read '
      'grade opens the file read-only [1229]', (tester) async {
    await prepareSurface(tester);
    final lite = await _shell(tester, _files());
    final picker = lite.shell.editorPicker;
    final csv = await picker.choicesFor(
      ForgeContentItem(Uri.parse('memory:/export'), contentType: 'text/csv'),
    );
    expect(csv.choices.map((c) => c.id), contains(forgeSheetEditorTypeId));
    final vcard = await picker.choicesFor(
      ForgeContentItem(Uri.parse('memory:/card'), contentType: 'text/vcard'),
    );
    expect(vcard.choices.map((c) => c.id), contains(forgeContactsEditorTypeId));

    await withAuthGrades(
      {'tom_forge_sheet_editor.editors.sheetEditor': TomAuthState.read},
      () async {
        // Through the picker, as Open and Open With open a file.
        await picker.open(ForgeContentItem(_stock));
        await pumpUntil(
          tester,
          () => lite.shell.systemState.activeEditor?.uri.path == _stock.path,
          what: 'the CSV file to open',
        );
        await tester.pumpAndSettle();
        final editor = lite.shell.systemState.activeEditor!;
        expect(editor, isA<ForgeSheetEditor>());
        expect(editor.authorizationReadOnly.value, isTrue);
        final grid = tester.widget<TomSheetGrid>(
          find.byKey(const Key('forge-sheet-grid')),
        );
        expect(grid.editor, isNull);
      },
    );
  });
}
