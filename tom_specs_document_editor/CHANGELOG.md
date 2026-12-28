# Changelog

## Unreleased

- **Flutter-layout content rendered live** (`tom_specs_editor_specification.md` §13 k, OE-3a; tom_forge oe3ad4rt1):
  - `SpecLayoutPreview` interprets the layout's source with `FlutterD4rt` (`tom_d4rt_flutter: ^3.0.3`, material_ui bridges), one implementation on every platform: since 3.0.3 its `dart:ui` bridges compile with dart2js, so the web build carries the interpreter; in a browser the run still fails in tom_d4rt (a `dart:io` `Platform.environment` read) and the field shows that reason with the source (tom_forge layoutweb1) under a material_ui `Material` host, in a bounded box with the source read-only below; the layout field shows it.
  - The interpreter is shared and granted no permission: a layout reaching for `dart:io`, files, the network or processes is refused (`tree.layoutRenderFailedMessage`).
  - A layout that does not parse, has no `build`, throws or returns no widget shows why.
  - Tests: `test/layout_preview_test.dart`.
- A code field's Dart editor is made in `tom_dart_editor`'s scope at the root (`DartEditorTexts.inPackageScope`), where the hosts mount the editor's words and grades.
- A value holding the reading notation is shown as a read view outside
  editing (`SpecNotationView`, also behind `SpecMarkdown`): divs collapsed,
  shown or compact, spans and citations as markers, dimmed or shown, by the
  reader's `SpecDocumentController.readingModes` (provided below the tree by
  `SpecReadingScope`); a tap shows the source in the field. The toolbar's
  *show all marked text* switch (`markdownTools.showAllSwitch`) shows every
  kind in its fullest mode. In strict mode the notation's findings are on the
  field's diagnostics badge and in the toolbar's count (`SpecDiagnostic`,
  `notationDiagnostics`, `SpecDocumentController.notationFindings`).
- The Markdown export of one root suggests `<root section id>.tomspecs.md`.
  An import of a stripped rendition (a readable header with a `drop` list)
  offers three ways: cancel (naming `tomspecs :spec-render --merge-onto`),
  merge it back onto the open document
  (`SpecDocumentController.mergeReadableMarkdown` over the runtime's
  `SpecStripMerge.merge`; three ways from the document at the header's
  commit when its revision, `documentRevision`, moved — the host reads it,
  `SpecDocumentPane.readableBase`), or import it as it is after naming the
  kinds it deletes.

## 0.4.0

- Track changes in authoring under the per-document switch
  (`SpecEditorSession.trackChanges`, the mode bar's chip, the reading view's
  button the same switch): a value typed in the tree is shown as typed and
  written as the reviewer's tracked change (`setMarked`, or
  `SpecDocumentReview.writeTracked` beside another author's mark).
- A search hit's matched text highlighted in the tree's value and in the
  reading view (`SpecDocumentController.searchHit`, `SpecSearchHit`).
- A search names each section a projection root shares with the Solution
  Blueprint once (`SpecDocumentSearch.searchAll`, `distinctSections`).

## 0.3.0

- Texts from Tom Core's text resources
  (`lib/resources/tom_specs_document_editor_en.json`) and every interactive
  element declared for authorization (`..._auth.json`, `edit` and `export`
  tags), read through `SpecDocumentTexts` (`SpecDocumentController.texts`,
  captured in the scope the controller is constructed in) and presented by
  grade. `ReviewControls` takes the `texts`; `SpecChange.summary` takes them;
  `MarkdownFileIo.saveText` / `openText` take the picker's `title`;
  `SpecDocumentPane.readOnlyTooltip` defaults to the editor's own wording.
  `kSpecDocumentReadOnlyTooltip`, `kGenerationInputsBandLabel` and
  `ReviewScope.label` are gone (`reviewScopeLabel`).

## 0.2.0

- The full TomSpecs editor (`tom_specs_editor_specification.md` §23): review
  mode with a reading view in the MD Browser component (answers, proposed
  answers, comments, inline comments, mark decisions, track changes, team
  consolidation), written back to the YAML form through the runtime; the
  review API `SpecDocumentReview`; reading options; search; collapsing kept
  with the review state; review badges and stepping; links with back and
  forward and external Markdown in a window of its own; the navigation
  contract (`SpecEditorSession`). Equivalence with the SOM conformance cases
  of review annotations in the YAML form.

## 0.1.0

- The TomSpecs document editor taken out of `tom_specs_editor` into a package
  of its own (`tom_specs_editor_specification.md` §4.5, DE1): the document
  controller (undo, change log `SpecChangeLog`), the compact tree and field
  editors (`SpecDocumentPane`, `SpecDocumentTreeView`), the root navigator
  (`RootNavigatorList`), the YAML codec, Markdown import and export, search
  through `tom_spec_engine` (`SpecDocumentSearch`), and the bundled spec model
  (`loadSpecModelFromAsset`). Rich Markdown through the MD Browser component;
  no Forge shell; builds for desktop, web, iOS and Android; debug mode.
