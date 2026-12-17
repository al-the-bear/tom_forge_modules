# Changelog

## Unreleased

* `MdContentPlugin.blockSyntaxes`: a plugin's `package:markdown` block
  syntaxes, which the preview parses with before the GitHub ones; their
  elements are rendered by the plugin's `inlineBuilders` (a block tag's
  builder says so with `isBlockElement`).
* A provider's failed save is no longer only logged: `saveToProvider`
  reports it through the new `MdEditorEventHandlers.onSaveFailed`
  (`DocumentSaveFailedEvent` with `error` and `stackTrace`) or, without that
  handler, rethrows it; the document stays dirty and `onSaved` is not
  fired. Auto-save catches the rethrow, so a failed auto-save raises no
  unhandled error. A save refused by `onBeforeSave`
  (`MdOperationBlockedException`) is rethrown as before.
* A provider's failed load is no longer only logged: `loadFromProvider`
  keeps the content, reports the failure through the new
  `MdEditorEventHandlers.onLoadFailed` (`DocumentLoadFailedEvent` with
  `error` and `stackTrace`) or, without that handler, rethrows it, and
  `saveToProvider` saves nothing to that provider until a load from it
  succeeds (`loadFailedFor`), so auto-save never writes over a document that
  could not be read.
* **Breaking:** `MdContentPlugin.buildPreview` takes `VoidCallback? onEdit` (was
  `required VoidCallback onEdit`). The preview panel passes `null` while the
  editor is read-only (`MdEditorSettings.readOnly`, also read-only by
  authorization), and a plugin then draws no edit affordance: the table
  preview shows no edit button.
* `MdEditor.readOnlyTooltip` (and `MdEditorToolbar.readOnlyTooltip`,
  `MdRawTextEditor.readOnlyTooltip`): while read-only, the buttons that change
  the document are shown greyed out with this tooltip instead of hidden.
* A read-only editor no longer undoes or redoes: the registered undo and redo
  actions (and their keys) are disabled, and the source pane's undo and redo
  buttons are hidden (or greyed out with `readOnlyTooltip`). Its code blocks
  offer no edit button and a plugin's preview opens no editor.
* The Markdown editor's own actions are this package's: `MdEditorActions`,
  `MdStandaloneIntegration` and `MdEditorDefaults` moved here from
  `tom_editors_shared` and are exported by `tom_md_editor.dart`.
* Code blocks are highlighted through `tom_text_highlight` (YAML, Markdown,
  JSON, shell, `.env`) in the same theme colours; a block in another
  language is plain. The overlay's `code_text_field` controller highlights
  through it too, and the raw editor's `MdSyntaxHighlightController` takes a
  `SyntaxHighlighter` (default `MdRawSyntaxHighlighter`, its own rules). No
  direct dependency on `highlight` or `flutter_highlight` any more.
* Plugin packages: Mermaid (`tom_md_mermaid`), math (`tom_md_math`), DocSpecs
  schemas (`tom_md_docspecs`), reviews (`tom_md_review`) and the HTTP document
  provider (`tom_md_http`) moved out of the core, which depends on none of
  them. Extension points: `MdEditor.plugins` / `MdPreviewPanel.plugins` and
  `createDefaultPluginRegistry(plugins:)` (core plugins: table, code),
  `MdContentPlugin.isEnabledBy`, `inlineSyntaxes` and `inlineBuilders`,
  `MdSchemaSupport` with `MdEditorController.setSchemaSupport` /
  `schemaSupport` / `hasSchema`, and `MdEditorController.editStructure`.
* Guarded line edits (`MdLineEdit`, `applyLineEdit`).
* Browsing: `MdLinkResolver`, `MdNavigationHistory`, `MdBrowserNavigator`,
  `MdFollowTail`, `MdFileFollower` and `MdEditorSettings.followTail`.
* Front matter: a file's leading YAML front matter (`---` … `---`) is shown
  verbatim in the rendered view instead of as a rule and a setext heading,
  and is no section (`MdFrontMatter`); a schema comment after it is found.
* Editing a section keeps everything before the first heading: the parsed
  document holds it as `MdDocument.preamble`, which `MdParser.toMarkdown`
  writes back. Before, a section edit rewrote the file without its front
  matter, its schema comment and any introductory text.

## 0.0.1

* TODO: Describe initial release.
