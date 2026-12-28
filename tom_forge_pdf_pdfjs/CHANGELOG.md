# Changelog

## Unreleased

- Builds for the browser (webwork 07_woneb16, OR-13 (c)): its desktop parts — the storage hook with a local path, the local file access, the login name, the served content — come from `forge_pdfjs_platform.dart`, and in a browser from `forge_pdfjs_platform_web.dart` (pdf.js from the application's assets, the document a blob URL, the file always read and written through its file system). Where the generic viewer's pages cannot be served the editor runs the `components` mode and offers no other (`servesMode`). `server` is a `ForgePdfJsServer` (the local content server on a desktop, none in a browser).
- The storage hook is asked for the file system `forgeFileSystemFor` names — the application's, else one a module contributes (`ForgeFileSystemsExtra`) (webwork 07_woneb15).
- The routes' evaluation harness (`tool/evaluation/`) is archived with the
  finished office/PDF prototype (`tom_archived`,
  `code/261227_05g_wst1-evaluation-harnesses`).
- The editor gets its file through the storage hook (`TomDocumentStorage`):
  `ForgePdfJsModule(storageOf:)` replaces `fileSystemFiles`;
  `ForgePdfJsEditor(storage:)`. Its controller takes a
  `TomPdfJsServedContent` (or `TomPdfJsOfflineContent` with
  `testBaseUri`), `tom_pdf_pdfjs`'s content.
- `ForgePdfJsEditor` follows `authorizationReadOnly`, across a mode switch
  too: the page takes no annotation or form edit, save, undo and redo are
  refused, the toolbar's buttons that change the document (and pdf.js's own
  annotation tools) are greyed out with the view's own not-permitted text
  (the adapter passes no tooltip),
  `capabilities.isReadOnly` is true; finding and copying go on, unsaved
  changes stay. Tests FPDFJS-RO-1, FPDFJS-RO-2.

## 0.1.0

- `ForgePdfJsEditor` (the pdf.js view as a Forge editor), its host
  `ForgePdfJsHost` and the kit module `ForgePdfJsModule` (choice
  `pdf.pdfjs`, offered under *Open With*), from `tom_forge_pdf_editors`,
  which is split by engine (CMP-9). Written against the kit: the module is a
  `ForgeKitModule`, the host reaches the application through `ForgeKitApi`,
  links go to the `openExternal` the application gives, outside changes are
  checked when the window regains focus (`windowFocusRegained`, by default
  the app lifecycle's resume). The view comes from `tom_pdf_pdfjs`; the host
  is a `TomPdfViewHost` (no engine).
- The debug flag is `kForgePdfJsDebug`, prefix `[FPJ]`.
- The PDF routes' evaluation harness (`tool/evaluation/`) is here, beside
  the comparison route.
