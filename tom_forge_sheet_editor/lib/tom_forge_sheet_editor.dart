/// Forge's sheet editor adapter: [ForgeSheetEditor] makes the sheet grid of
/// `tom_sheet_ui` a Forge editor over the kit (`tom_forge_kit`), and
/// [forgeSheetEditorType] is the editor type an application opens `.csv`
/// files (and `text/csv` content) with. The CSV itself is `tom_sheet`'s
/// `SheetCsvCodec`.
library;

export 'src/forge_sheet_editor.dart';
export 'src/sheet_editor_type.dart';
