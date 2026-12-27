# Changelog

## Unreleased

- The storage hook is asked for the file system `forgeFileSystemFor` names — the application's, else one a module contributes (`ForgeFileSystemsExtra`) — so a Webwork document's PDF file section opens in the PDFium editor in Webforge (webwork 07_woneb15).
- The editor gets its file through the storage hook (`TomDocumentStorage`,
  shared with the office editor): `ForgePdfiumModule(storageOf:)` replaces
  `fileSystemFiles`; a file has a local path when the application's file
  system is a local one (`tomDocumentStorageOf`), not by its URI's scheme.
  `ForgePdfEditor(storage:)`. `forgePdfTestStorageOf` (testing package)
  stands a test's in-memory file system in for a local disk.
- `ForgePdfEditor` follows `authorizationReadOnly`: annotations and form
  fields take no edit, save, undo and redo are refused, the tool bar's
  buttons that change the document are greyed out with the editor's own
  not-permitted text (the adapter passes no tooltip), `capabilities.isReadOnly` is true; finding
  and copying go on, unsaved edits stay. Tests FPDF-RO-1, FPDF-RO-2.

## 0.1.0

- `ForgePdfEditor` (the PDFium editor as a Forge editor), its host
  `ForgePdfHost` and the kit module `ForgePdfiumModule` (choice
  `pdf.pdfium`, the default for `.pdf`), from `tom_forge_pdf_editors`, which
  is split by engine (CMP-9). Written against the kit: the module is a
  `ForgeKitModule`, the host reaches the application through `ForgeKitApi`
  (notifications, the find action, the editor host), links go to the
  `openExternal` the application gives, outside changes are checked when the
  window regains focus (`windowFocusRegained`, by default the app
  lifecycle's resume). The engine comes from `tom_pdf_pdfium`; the host's
  `engineStatus` is the located `TomPdfiumLibrary`.
- The debug flag is `kForgePdfiumDebug` (was `kForgePdfDebug`), prefix
  `[FP]`.
