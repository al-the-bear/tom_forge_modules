# Changelog

## Unreleased

- The history runs on `TomUndoStack` (from `tom_editors_shared`): each edit is the sheet before and after it, and the history keeps the newest 100 edits, as every other editor's does (tom_forge forgeundo1).

## 0.1.0

- The sheet kind of single-section Webwork documents (webwork 07_woneb25): `forgeSheetSectionKind` and `ForgeSheetEditor.document`, which reads a spreadsheet section's body (`SheetCodec`) from a `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` file and saves it back itself; graded `editors.sheetDocumentEditor`.
- The sheet editor adapter (webwork 07_woneb12): `forgeSheetEditorType`, the `.csv` editor type offered by extension and by content type (`text/csv`), and `ForgeSheetEditor` over the kit, with its history, read-only grade, texts and authorization.
