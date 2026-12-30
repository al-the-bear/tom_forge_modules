# Tom Forge Suite

Tom Forge with all of its functionality, as a library an application starts
from.

`package:tom_forge_suite/forge_suite.dart` composes Tom Forge with all of
its functionality, so an app built on Forge starts from it instead of copying
Forge's setup. Tom Forge's own application (`tom_forge/tom_forge_app`) is
`ForgeSuiteLauncher` with no extensions; Webforge (`app_webwork`) adds
Webwork through extensions. An application depends on this library, never on
another application.

## What it composes

- `composeForgeSuite(shell:, workspaceRoot:, navigatorKey:, extensions:,
  dartSummaryAssets:)` registers Forge's modules (the shell module,
  `ForgeAppModule`, `WebsiteEditorModule`, `ForgeQuestsModule` — the quest
  applications, from `tom_forge_quests` — and the office and PDF editors'
  kit modules), adds the tom_forge application
  (`forgeApplicationId`), then each `ForgeSuiteExtension`'s modules (activated
  and registered after Forge's), the file editors module, the extensions'
  applications (added after the tom_forge one), and restores the applications
  open at the last exit. The suite carries
  `navigatorKey`, which an extension module raises its dialogs on.
- **The file editors.** `suite.fileEditorsModule` (`tom_forge_file_editors`)
  opens Markdown, YAML, todo files, `.env` and other text in the editor of
  their kind, each over a `ForgeFileSession` that keeps the file's bytes and
  saves it; the Markdown and YAML kinds are the adapters' file kinds the
  suite registers with it (`forgeSuiteFileKinds`). It is registered after the extensions' modules, so a module that
  opens its own files (a Webwork document) is asked first, and it leaves a
  file to another module's editor that takes it (`tom.website-editor.yaml`),
  Dart files to the shell's Dart editor, a file they would only open as
  plain text to an editor type of the shell that takes its extension (the
  sheet editor's `.csv`, the contacts editor's `.vcf`), and an extension the
  user gave a default editor to that editor. An extension replaces Forge's editor of a
  kind through `ForgeSuiteExtension.fileEditorBuilders`, keyed by the kind's
  id (Webforge's rich Markdown editor under the Markdown kind's id, `markdown`), and offers another beside it for some files through
  `ForgeSuiteExtension.fileEditorAlternatives` — Open With lists both
  (Webforge's TomSpecs editor for spec documents).
- **The editor types.** `ForgeSuiteLauncher` makes its shells with Forge's
  desktop components: the terminal, the platform keychain, the desktop host
  and the editor types of the Markdown, Dart, YAML, sheet (`.csv`,
  `text/csv`; `tom_forge_sheet_editor`) and contacts (`.vcf`, `text/vcard`;
  `tom_forge_contacts_editor`) adapters, each made in its package's scope.
  The editor picker offers each by extension and content type.
- **The office editors**, one kit module per route.
  `suite.officeLokModule` (`ForgeOfficeLokModule`, `tom_forge_office_lok`)
  opens `.docx .xlsx .pptx .odt .ods .odp` and the older `.doc .xls .ppt
  .rtf` in the LibreOfficeKit editor (the default; the installed LibreOffice
  through `tom_office_host` from the binaries layer) and adds LibreOffice's
  row to *External Tools*; `suite.officeZetaOfficeModule`
  (`ForgeZetaOfficeModule`, `tom_forge_office_zetaoffice`) offers ZetaOffice
  in a webview under *Open With*, and the suite wires it into the
  LibreOfficeKit module as its alternative route
  (`ForgeOfficeAlternativeRoute`: the missing-LibreOffice panel's *Open with
  ZetaOffice*, and the file-type default when it names ZetaOffice). Both are
  registered after the quests module, LibreOfficeKit first, before the PDF
  editors and the extensions' modules; the file editors leave those files to
  them; `.csv` opens in the sheet editor, the office editors offered for it
  under *Open With*. `composeForgeSuite(officeLokModule:, officeZetaOfficeModule:)`
  takes other modules (a test's, whose detection starts no process). The
  passwords of protected office files are `suite.officePasswords`
  (`ForgeOfficePasswordHosts`, `tom_forge_office_lok`): the LibreOfficeKit
  module asks its hosts in order before the user, and a host that keeps
  passwords (`TomOfficePasswordKeeper`) names where a file is kept and
  offers *Remember* in the prompt. An extension adds its hosts through
  `ForgeSuiteExtension.officePasswords`, once its modules are registered (so
  a host reaches its module's state; Webforge: the Webwork session's KDBX
  documents); `composeForgeSuite(officePasswords:)` names the hosts object,
  so a module given through `officeLokModule` is made with the same. The
  Tom Secrets Manager's host (`TomSecretsOfficePasswords`,
  `tom_office_secrets`, made by `forgeOfficeSecretsPasswords`) is asked
  last, after the extensions' hosts, so an application's own password wins:
  it fills a password the manager holds for a file and offers to save a
  typed one after the file opened. It reads a file's bytes from the shell's
  file system and keeps the files answered *Never for this file* in the
  shell's state store (`forge.officeSecrets.never`);
  `composeForgeSuite(officeSecretsPasswords: false)` leaves it out.
- **The PDF editors**, one kit module per engine. `suite.pdfiumModule`
  (`ForgePdfiumModule`, `tom_forge_pdf_pdfium`) opens every `.pdf` in the
  PDFium editor (the default); `suite.pdfJsModule` (`ForgePdfJsModule`,
  `tom_forge_pdf_pdfjs`) offers pdf.js under *Open With*. Both are registered
  after the office editors, PDFium first, and before the extensions'
  modules, so an extension's PDF editor adds a choice rather than replacing
  the default, and the file editors leave PDFs to them. An app that takes
  `tom_forge_pdf_pdfium` alone has no webview and no pdf.js (R6).
- **Single-section Webwork documents.** `suite.sectionDocumentsModule`
  (`ForgeSectionDocumentsModule`, `tom_forge_section_documents`) opens a
  `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` file of one section in
  the editor of its kind (sheet, contacts, board) and saves it back into the
  container. It is registered after the PDF editors and before the
  extensions' modules: a document it cannot open in a kind (several
  sections, another body type, a file of another storage) is handed on
  (`ForgeKitApi.handOnUri`) to an extension that opens it — Webwork in
  Webforge — and a single-section one offers the extension's editors for its
  body type beside the kinds'. `composeForgeSuite(sectionDocumentKey:)`
  answers a KDBX document's key instead of the key dialog.
- `resolveForgeWorkspace(folder)` resolves a picked folder to its workspace
  root and state.
- `ForgeSuiteLauncher(appName:, extensions:, workspace:, dartSummaryAssets:,
  onComposed:)` is the root widget: the welcome page — or straight away the
  folder `workspace` names — then the shell over the folder; `onComposed` is
  called with each composed suite.

## The Dart editor's summaries

This package carries `assets/summaries/sdk_summary.sum` and
`assets/summaries/dart-editor/packages.sum` (with their stamps), the pair
tom_dart_editor_bundler builds in `tom_dart_editor_test` and copied here
(`tom_dart_editor_test`'s SUM-2 checks the copy). Every app on the suite ships
them under this package's prefix, which Flutter gives a dependency's assets:
`forgeSuiteDartSummaries`, the default of `composeForgeSuite` and
`ForgeSuiteLauncher`. An app that carries a pair of its own passes it.

## Texts

The suite's texts (the app module's actions, the status bar, the output
channels, the tom_forge application's tabs) are this package's
(`lib/resources/tom_forge_suite_en.json`, with its authorization file), read
under the scope `tom_forge_suite` (`forgeAppScope`): an application mounts
the package under that scope in its `buildkit.yaml` `tom-resources`, as Tom
Forge's does. `forgeAppTextResources` and `forgeAppAuthorization` name the
Tom Forge application's assembled files.

## Website module layout

`composeForgeSuite` registers `WebsiteEditorModule` on every launch and places its four
views (the module exposes each individually for host placement, rather than the
host parsing `module.views` by title):

| View | Panel placement |
| --- | --- |
| `controlView` (Control) | left panel → **Website** tab |
| `contentView` (Content) | left panel → **Website** tab |
| `structureView` (Structure) | left panel → **Website** tab |
| `previewView` (Preview) | bottom panel → **Web Preview** tab |

`tom_forge_app`'s `website_editor_wiring_test.dart` guards this contract (all four views are
exposed and activation is safe without a `tom.website-editor.yaml`).

## Licence

BSD-3-Clause, like the rest of Tom Forge.
