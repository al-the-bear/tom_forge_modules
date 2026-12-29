/// Forge's board editor adapter: [ForgeBoardEditor] makes the kanban board of
/// `tom_board_ui` a Forge editor over the kit for a single-section Webwork
/// document holding a kanban section, and [forgeBoardSectionKind] is the
/// kind an application hands to `ForgeSectionDocumentsModule`. The body and
/// its conditions are `tom_board`'s (`BoardCodec`, `boardMatchGrammar`).
library;

export 'src/board_section_kind.dart';
export 'src/forge_board_editor.dart';
