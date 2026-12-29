import 'package:material_ui/material_ui.dart';
import 'package:tom_document_format/tom_document_format.dart'
    show TomDocumentBodyTypes;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';

import 'forge_board_editor.dart';

/// The id of the board kind of single-section documents (its editor choice).
const forgeBoardSectionKindId = 'boardDocument';

/// The board kind of single-section documents: a `.webwork` folder,
/// `.webwork.zip` or `.webwork.kdbx` file holding one kanban section, in
/// [ForgeBoardEditor]. Offered for content of the kanban body type; graded
/// as `editors.boardDocumentEditor`.
///
/// Each call makes a new kind in the current scope: an application calls it
/// in the scope it mounts this package under (by default the package name,
/// `tom_forge_board_editor`; the board's words are mounted below it,
/// `<scope>.tom_board_ui`) and hands it to `ForgeSectionDocumentsModule`.
ForgeSectionKind forgeBoardSectionKind() {
  final textScope = ForgeTextScope();
  return ForgeSectionKind(
    id: forgeBoardSectionKindId,
    bodyType: TomDocumentBodyTypes.kanban,
    label: const ForgeText.id('editors.boardDocumentEditor.title'),
    description: const ForgeText.id('editors.boardDocumentEditor.description'),
    icon: Icons.view_kanban_outlined,
    textScope: textScope,
    create: (request) =>
        ForgeBoardEditor.document(request, textScope: textScope),
  );
}
