import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'forge_sheet_editor.dart';

/// The id of the sheet editor type and of its editors
/// ([ForgeEditorOfType.editorTypeId]).
const forgeSheetEditorTypeId = 'sheet';

/// The content types a CSV file is offered by in the editor picker.
const forgeSheetContentTypes = ['text/csv', 'text/comma-separated-values'];

/// The sheet editor type: `.csv` files, and content of type `text/csv`, in
/// [ForgeSheetEditor] — the sheet grid of `tom_sheet_ui` over the file's
/// comma-separated values.
///
/// Each call makes a new type in the current scope, where its texts are
/// read, it is graded (`editors.sheetEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_sheet_editor`; the grid's words are
/// mounted below it, `<scope>.tom_sheet_ui`) and takes it with the other
/// editor types it opens files with (the panel shell:
/// `ForgeShellComponents(editorTypes: [...])`). An `.xlsx` workbook is not
/// this type's: it opens in the office editor.
ForgeKitEditorType forgeSheetEditorType() {
  final textScope = ForgeTextScope();
  return ForgeKitEditorType(
    id: forgeSheetEditorTypeId,
    label: const ForgeText.id('editors.sheetEditor.title'),
    description: const ForgeText.id('editors.sheetEditor.description'),
    extensions: const ['csv'],
    contentTypes: forgeSheetContentTypes,
    icon: Icons.grid_on_outlined,
    textScope: textScope,
    create: (request) => ForgeSheetEditor(
      uri: request.uri,
      content: request.content,
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
