# tom_webwork_spreadsheets

Webwork's **spreadsheet content type** as a section binding (D7, the Webwork
strategy, section 2.3 C2): `WebworkSheetSectionView` puts a spreadsheet section
into `tom_sheet_ui`'s grid and is the grid's editor. The grid, its formula bar,
its clipboard, its row heights and its *Show as Dart* panel are the module's;
what is Webwork's here is the section:

- **Reading and writing the body.** The view reads the body (the Webwork
  strategy, section 5.3) through core's `WebworkSheetCodec` — or, where the
  render scope carries the shell's `WebworkSheetEngines`, takes the sheet and
  its engine from it, so an edit here recalculates every open sheet that reads
  this one and the grid repaints when an edit elsewhere changed one of its cells
  (D7 §2.3). It implements `TomSheetEditor`: a typed edit is stored with
  `storeSheetInSection`, paste, fill, clear, row heights and column widths go
  through `tom_webwork_structure`'s operations (`webworkPasteSheetCells`,
  `webworkFillSheetCells`, …), each one undo group, and a row or column
  operation goes to the render scope's `restructureSheet` where there is a shell
  — so other open documents and the annotation anchors follow, as one Undo — and
  to `webworkRestructureSheet` where there is not. The view **reloads** when the
  body is rewritten by anything else — an undo, a merge, a script, a row
  operation — rather than writing back the copy it held.
- **Section cells** (D7 §5.2). A `$ref` cell is drawn through the shell's
  `WebworkEmbedView` at render depth 3 (the Webwork strategy, section 3.7),
  scrolling within its row (4× the base height unless the row says otherwise);
  it takes no typing, its reference shows read-only in the formula bar, and
  *Open section* opens it as a tab. A copy carries a section cell's plain text,
  and a paste makes another transclusion of the same section with the slot it
  needs, rebased into another document, or is refused — "Not pasted" — when the
  section would embed the sheet in itself.
- **References between sheets** (D7 §2.3). A cross-section reference shows its
  target's headline as a tooltip on the cell and in the bar
  (`webworkFormulaReferenceHeadlines`); the bar's *Insert a reference* runs
  the render scope's `pickSheetReference`. The stored form is always the UUID
  reference.
- **Commands** (D7 §5.3). `commandsAt` is the grid's list with *Embed section
  in cell…* (the shell's picker and cycle refusal) and *Open section* added,
  drawn as the cell's context menu and, through
  `WebworkContentViewContext.onFrameCommands`, as the section frame's overflow
  menu. The six row and column commands are the D12 §3.3 table's
  `webwork.sheet.*` actions, and the view reports its current cell (A1 until
  one is chosen) through `onActionFocus`, performing them itself.
- **Selection anchors.** The selected cell is reported as a D2 §4.1 block —
  its A1 reference, which `webworkSectionPlainText` resolves — and an empty
  cell is not.
- **Read-only** (D5 §5 merge panes): the grid is given no editor, so it
  scrolls, selects and copies and changes nothing.
- **Malformed bodies**: a body the codec refuses (a column key that is not its
  position's letters, D7 §1.1) shows the reason instead of a grid.

The package is kept as the binding rather than folded into W5, as the calendar
binding is: it is the one place that joins the grid to sections, engines,
embeds and the shell's actions.

The sheet model, its codec and the row and column operation are `tom_sheet`'s;
the formula engine is `tom_formula`'s; core binds them to sections
(`WebworkSheetCodec`, `WebworkSheetReferences`, `webworkSheetEngine`). That is
load-bearing: D5 §7 projects a sheet as **computed values, not formulas**, and
the serialize visitor runs headless — in export backends, print jobs and D35
agent tools — where no widget package can be reached.

## Texts and authorization

The view's own texts and elements are in `lib/resources/`
(`tom_webwork_spreadsheets_en.json`, `tom_webwork_spreadsheets_auth.json`),
read under the package's name; the grid is constructed under `tom_sheet_ui`,
whose texts the roots mount too. A grid whose `tom_sheet_ui.grid.sheetEditor`
is below `write` changes nothing.

## Entry point

`package:tom_webwork_spreadsheets/tom_webwork_spreadsheets.dart` — the only one.

## Example

```dart
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

void main() {
  final sheet = const WebworkSheetCodec().sheetFromContent({
    'columns': [
      {'key': 'A'},
      {'key': 'B'},
    ],
    'cells': {
      'A1': {'value': 10},
      'A2': {'value': 32},
      'B1': {'formula': '=SUM(A1:A2)'},
    },
  });

  final engine = SheetEngine(sheet.cells);
  print(engine.valueOf(CellAddress.parse('B1'))); // 42

  // An edit recalculates its dependents.
  engine.setValue(CellAddress.parse('A1'), 8);
  print(engine.valueOf(CellAddress.parse('B1'))); // 40
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

Rendering that sheet — into a printed page, a PDF, an HTML file or the
clipboard — goes through the serialize visitor, which prints `42`, never
`=SUM(A1:A2)`.

License: BSD-3-Clause (see `LICENSE`).

Status: 0.1.0 — green under `flutter test`, with no network, credential or
device needed.
