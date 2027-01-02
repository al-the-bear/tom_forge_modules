/// webwork 07_woneb12 — the sheet editor adapter: a CSV file in the sheet
/// grid as a Forge editor.
///
/// - SE-1: the editor picker offers the type for a `.csv` file and for
///   `text/csv` content, not for other text;
/// - SE-2: the type's grade: read opens read-only, none withholds it;
/// - SE-3: an edit of the grid is one step of the editor's history, the file
///   is written back as CSV, and saving marks it clean;
/// - SE-4: read-only, the grid has no editor and nothing changes;
/// - SE-5: undo and redo walk the history one edit at a time, and an edit
///   after an undo ends the redo future;
/// - SE-6: the history keeps the newest 100 edits (TomUndoStack's bound).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;

const _csv = 'Item,Qty\r\nApples,3\r\nPears,=B2*2\r\n';

ForgeKitEditorType _type() =>
    forgeInScope('tom_forge_sheet_editor', forgeSheetEditorType);

ForgeEditorPicker _picker(ForgeKitEditorType type) => ForgeEditorPicker(
  modules: () => const [],
  defaults: ForgeKitPreferences(),
  editorTypes: () => [type],
  choiceForType: (type) => ForgeKitEditorChoice(
    id: type.id,
    label: type.labelText,
    icon: Icons.grid_on_outlined,
    open: (_) {},
  ),
);

ForgeSheetEditor _editor({String content = _csv}) => _type().create(
  ForgeKitEditorRequest(
    uri: Uri.file('/workspace/stock.csv'),
    content: content,
    module: ForgeTestModule(),
  ),
) as ForgeSheetEditor;

Future<TomSheetGrid> _pump(WidgetTester tester, ForgeSheetEditor editor) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: editor.buildMain)),
    ),
  );
  await tester.pumpAndSettle();
  return tester.widget<TomSheetGrid>(find.byKey(const Key('forge-sheet-grid')));
}

void main() {
  test('SE-1: offered for .csv files and text/csv content [1229]', () async {
    final type = _type();
    expect(type.id, forgeSheetEditorTypeId);
    final picker = _picker(type);
    final byExtension = await picker.choicesFor(
      ForgeContentItem(Uri.file('/w/stock.csv')),
    );
    expect(byExtension.choices.map((c) => c.id), ['sheet']);
    final byType = await picker.choicesFor(
      ForgeContentItem(Uri.parse('memory:/export'), contentType: 'text/csv'),
    );
    expect(byType.choices.map((c) => c.id), ['sheet']);
    final other = await picker.choicesFor(
      ForgeContentItem(Uri.file('/w/notes.txt'), contentType: 'text/plain'),
    );
    expect(other.choices, isEmpty);
  });

  test('SE-2: graded read it opens read-only, graded none it is withheld '
      '[1229]', () async {
    await withAuthGrades(
      {'tom_forge_sheet_editor.editors.sheetEditor': TomAuthState.read},
      () async {
        final choices = await _picker(_type())
            .choicesFor(ForgeContentItem(Uri.file('/w/stock.csv')));
        expect(choices.gradeOf(choices.choices.single), TomAuthState.read);
        expect(choices.canOpen(choices.choices.single), isTrue);
      },
    );
    await withAuthGrades(
      {'tom_forge_sheet_editor.editors.sheetEditor': TomAuthState.none},
      () async {
        final choices = await _picker(_type())
            .choicesFor(ForgeContentItem(Uri.file('/w/stock.csv')));
        expect(choices.choices, isEmpty);
        expect(choices.withheld, 1);
        expect(choices.isRefused, isTrue);
      },
    );
  });

  testWidgets('SE-3: an edit is one history step; the file is written back '
      'as CSV; saving marks it clean [1229]', (tester) async {
    final editor = _editor();
    final grid = await _pump(tester, editor);
    expect(editor.title.value, 'stock.csv');
    expect(editor.getContent(), _csv);
    expect(editor.isDirty.value, isFalse);
    expect(editor.isActionEnabled(_undo), isFalse);

    final at = CellAddress.parse('B2');
    await grid.editor!.paste(SheetClip.fromText('9', at: at), at);
    await tester.pumpAndSettle();
    expect(editor.isDirty.value, isTrue);
    expect(editor.getContent(), 'Item,Qty\r\nApples,9\r\nPears,=B2*2\r\n');

    expect(editor.executeAction(_undo), isTrue);
    await tester.pumpAndSettle();
    expect(editor.getContent(), _csv);
    expect(editor.isDirty.value, isFalse, reason: 'back to the file');
    expect(editor.executeAction(_redo), isTrue);
    expect(editor.sheet.cells[at]!.value, 9);

    editor.markClean();
    expect(editor.isDirty.value, isFalse);
    expect(editor.isActionEnabled(_undo), isTrue, reason: 'history kept');

    expect(editor.replaceContent('a,b\r\n'), isTrue);
    expect(editor.isDirty.value, isFalse);
    expect(editor.isActionEnabled(_undo), isFalse, reason: 'a fresh history');
    expect(
      editor.sheet.cells[CellAddress.parse('B1')],
      isA<FormulaCell>().having((c) => c.value, 'value', 'b'),
    );
  });

  testWidgets('SE-5: undo and redo restore each edit in turn; an edit after '
      'an undo leaves nothing to redo [0102]', (tester) async {
    final editor = _editor();
    final grid = await _pump(tester, editor);
    final at = CellAddress.parse('B2');
    Future<void> put(String text) async {
      await grid.editor!.paste(SheetClip.fromText(text, at: at), at);
      await tester.pumpAndSettle();
    }

    Object? value() => editor.sheet.cells[at]!.value;
    await put('4');
    await put('5');
    await put('6');
    expect(value(), 6);

    for (final expected in [5, 4, 3]) {
      expect(editor.executeAction(_undo), isTrue);
      expect(value(), expected);
    }
    expect(editor.isActionEnabled(_undo), isFalse);
    expect(editor.getContent(), _csv);

    for (final expected in [4, 5, 6]) {
      expect(editor.executeAction(_redo), isTrue);
      expect(value(), expected);
    }
    expect(editor.isActionEnabled(_redo), isFalse);

    expect(editor.executeAction(_undo), isTrue);
    expect(editor.isActionEnabled(_redo), isTrue);
    await put('7');
    expect(editor.isActionEnabled(_redo), isFalse, reason: 'future ended');
    expect(editor.executeAction(_undo), isTrue);
    expect(value(), 5);
  });

  testWidgets('SE-6: the history keeps the newest 100 edits [0102]', (
    tester,
  ) async {
    final editor = _editor();
    final grid = await _pump(tester, editor);
    final at = CellAddress.parse('B2');
    for (var i = 1; i <= 101; i++) {
      await grid.editor!.paste(SheetClip.fromText('$i', at: at), at);
    }
    await tester.pumpAndSettle();
    var undone = 0;
    while (editor.executeAction(_undo)) {
      undone++;
    }
    expect(undone, 100);
    expect(editor.sheet.cells[at]!.value, 1, reason: 'the oldest edit stays');
  });

  testWidgets('SE-4: read-only, the grid takes no edit and the history is '
      'refused [1229]', (tester) async {
    final editor = _editor();
    var grid = await _pump(tester, editor);
    final at = CellAddress.parse('A2');
    await grid.editor!.paste(SheetClip.fromText('Plums', at: at), at);
    await tester.pumpAndSettle();

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    grid = tester.widget<TomSheetGrid>(
      find.byKey(const Key('forge-sheet-grid')),
    );
    expect(grid.editor, isNull);
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.isActionEnabled(_undo), isFalse);
    expect(editor.executeAction(_undo), isFalse);
    expect(editor.sheet.cells[at]!.value, 'Plums');

    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.executeAction(_undo), isTrue);
    expect(editor.sheet.cells[at]!.value, 'Apples');
  });
}
