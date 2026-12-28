# Changelog

## Unreleased

- Builds for the browser (webwork 07_woneb16, FQ-4 (b)): `tom_office_zetaoffice` by conditional import (its `web.dart` in a browser), and the platform's defaults from `forge_zetaoffice_platform.dart` / `forge_zetaoffice_platform_web.dart` — on a desktop the cache and the content server, in a browser ZetaOffice from allotropia's CDN, the host page from the application's assets and the document as blob URLs. `fileDownload` (default: the browser's download in a browser, none on a desktop) offers the file when ZetaOffice fails in use.
- The storage hook is asked for the file system `forgeFileSystemFor` names — the application's, else one a module contributes (`ForgeFileSystemsExtra`) (webwork 07_woneb15).
- The routes' evaluation harness (`tool/evaluation/`) is archived with the
  finished office/PDF prototype (`tom_archived`,
  `code/261227_05g_wst1-evaluation-harnesses`).

## 0.3.0

- The editor gets its file through the storage hook (`TomDocumentStorage`,
  shared with the other office and PDF editors): `ForgeZetaOfficeModule(
  storageOf:)`, default `tomDocumentStorageOf`, so a file of a file system
  without local paths opens too (its bytes, saved back through the file
  system). `ForgeZetaOfficeEditor(storage:)`.
- `zetaServing` takes no arguments (`TomZetaOfficeServer` reads the document
  through the access the controller gives it).

## 0.2.0

- Read-only by authorization: while `authorizationReadOnly` is true
  `ForgeZetaOfficeEditor` holds the document read-only in ZetaOffice
  (`TomZetaOfficeController.setReadOnly`), refuses save, undo and redo,
  reports `capabilities.isReadOnly` and the title extension
  `ZetaOffice, read-only`; a document with unsaved changes keeps them and
  saves them once the grade ends. Tests `FZO-RO-1`, `FZO-RO-2`.

## 0.1.0

- The ZetaOffice office adapter, moved out of `tom_forge_office_editors`
  (split by route, R6): `ForgeZetaOfficeModule` (a kit module, no shell; opens a
  file itself when the file-type default names `office.zetaoffice`, or with
  `opensByDefault`), `ForgeZetaOfficeEditor` over `tom_office_zetaoffice`,
  `ForgeZetaOfficeHost`, `ForgeZetaOfficeKind`, `kForgeZetaOfficeDebug` (`[FZO]`).
- The office routes' evaluation harness moved here (`tool/evaluation/`), onto
  `tom_office_zetaoffice`.
