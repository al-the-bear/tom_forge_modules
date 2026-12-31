/// The sheet editor under Forge's undo conformance harness (the history
/// contract, `editor_component_contract.md` §2).
///
/// The document is a CSV file whose cell A1 holds the harness's text: typing
/// is an edit of that cell through the grid's editor (one step of the
/// history, as a cell edit is), and what a view shows is the cell of the
/// sheet its grid draws. Skipped, with the reason: the caret check (a grid
/// has a selected cell, no text caret).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';

final _a1 = CellAddress.parse('A1');

/// Drives a [ForgeSheetEditor] through the checks over cell A1.
class _SheetSubject extends ForgeUndoSubject {
  _SheetSubject(String savedText)
    : editor = forgeInScope(
        'tom_forge_sheet_editor',
        () => ForgeSheetEditor(
          uri: Uri.file('/workspace/undo.csv'),
          content: savedText,
          module: ForgeTestModule(),
        ),
      );

  @override
  final ForgeSheetEditor editor;

  TomSheetGrid _grid(WidgetTester tester, Finder view) =>
      tester.widget<TomSheetGrid>(
        find.descendant(of: view, matching: find.byType(TomSheetGrid)),
      );

  static String _cell(Sheet sheet) => sheet.cells[_a1]?.value?.toString() ?? '';

  @override
  Future<void> type(WidgetTester tester, String text) async {
    final grid = _grid(tester, find.byKey(forgeUndoMainView));
    await grid.editor!.paste(
      SheetClip.fromText(_cell(editor.sheet) + text, at: _a1),
      _a1,
    );
    await tester.pump();
  }

  @override
  String textOf(WidgetTester tester) => _cell(editor.sheet);

  @override
  String textOfView(WidgetTester tester, Finder view) =>
      _cell(_grid(tester, view).sheet);
}

void main() {
  runForgeUndoConformance(
    'Sheet editor',
    _SheetSubject.new,
    skip: const {
      ForgeUndoCheck.caretAfterUndoAndRedo:
          'a grid has a selected cell, not a text caret: undo restores the '
          'sheet, the selection is the grid\'s',
    },
  );
}
