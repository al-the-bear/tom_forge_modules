# Changelog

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
