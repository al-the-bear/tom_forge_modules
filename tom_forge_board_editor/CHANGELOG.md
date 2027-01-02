# Changelog

## Unreleased

- The history runs on `TomUndoStack` (from `tom_editors_shared`): each edit is the board state before and after it, and the history keeps the newest 100 edits, as every other editor's does (tom_forge forgeundo1).

## 0.1.0

- The board kind of single-section Webwork documents (webwork 07_woneb25): `forgeBoardSectionKind` and `ForgeBoardEditor`, the kanban board of `tom_board_ui` over a kanban section's body (`BoardCodec`) and its inline items, with its history, read-only grade, texts and authorization; it saves the document itself.
