/// Webwork's **spreadsheet content type**: the section binding of
/// `tom_sheet_ui`'s grid over the spreadsheet body (the Webwork strategy,
/// section 5.3; C2 in its section 2.3).
///
/// [WebworkSheetSectionView] is the section's editor: it reads the body —
/// or takes the sheet and its engine from the shell's `WebworkSheetEngines`
/// — and writes every change through core's operations, draws section cells
/// with the shell's embed view, and offers the grid's commands in the
/// section frame's menu and as the D12 §3.3 `webwork.sheet.*` actions.
///
/// The grid, the formula bar, the clipboard and the *Show as Dart* panel are
/// `tom_sheet_ui`'s; the sheet model, its codec and the row and column
/// operation are `tom_sheet`'s; the formula engine is `tom_formula`'s.
/// What is Webwork's — reading and storing a section's body, the D5 §7
/// projection, section cells, references between sections — is
/// `tom_webwork_core`'s and `tom_webwork_structure`'s, plain Dart, because
/// the serialize visitor and the agent tools run headless.
///
/// License: BSD-3-Clause.
library;

export 'src/sheet_section_view.dart';
