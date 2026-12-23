# Changelog

## 0.2.0

- The Markdown editor is made below the adapter's scope, where Tom Forge's hosts mount `tom_md_editor` (`<adapter scope>.tom_md_editor`, `forgeMdEditorScoped`), and its plugins below the editor's (`<adapter scope>.tom_md_editor.tom_md_mermaid`, `.tom_md_math`, `.tom_md_docspecs`), so every copy of the adapter carries the editor's words and grades.

- **Read-only by authorization:** while `authorizationReadOnly` is set the
  editor takes no edit — the source pane is read-only, the formatting tool
  bar and the source pane's undo and redo are greyed out with
  `forgeNotPermittedTooltip()`, undo, redo and save are refused
  (`isActionEnabled` false, `executeAction` false), the text editor API's
  edits change nothing and `capabilities.isReadOnly` is true; the preview,
  copy and find keep working.
- The Markdown file kind's choice is its own element,
  `editors.markdownEditor` (its title and its declaration), graded in the
  scope the kind was made in.
- **Texts and authorization in the package's resource files**
  (`lib/resources/tom_forge_md_editor_en.json`, `tom_forge_md_editor_auth.json`): the editor's
  name and purpose, its title without a file and the settings page's
  titles and labels, read by ids (no English in the code); the editor and
  every element of the settings page declared.
- **`forgeMarkdownEditorType()` and `forgeMarkdownFileKind()`** are functions that make the type and the kind in
  the scope they are called in, where their texts are read and the editor is
  graded; an application calls them in the scope it mounts the package
  under (its package name). The top-level constants are gone. The editor
  takes the type's `textScope`.
- `ForgeMarkdownEditorConfiguration`: the Markdown editor's options as a
  configuration description (the shared text settings and the editor's
  layout, raw editor, main panel, tree, features, code blocks, tables,
  search, behaviour and schema folder), given to
  `forgeMarkdownEditorType.configuration`; the panel shell shows it as the
  *Markdown Editor* section in place of its hand-written one, same keys and
  defaults.
- `forgeMarkdownEditorType` carries the editor's own actions
  (`ForgeKitEditorType.actionDescriptors`: `MdEditorActions.descriptors`, now
  the editor package's), which the panel shell lists before an editor is
  open.
- The Markdown file kind `forgeMarkdownFileKind` (a `ForgeKitFileKind`) and its editor
  `ForgeMarkdownFileEditor`, moved here from `tom_forge_file_editors`: the editor
  over a `ForgeFileSession`, bound through the kit's `ForgeSessionFile` and
  framed by `tom_forge_shared_ui`'s `ForgeSessionFileFrame`, now also taking
  the application's `ForgeKitApi` (`api:`). An application registers the
  kind with its file module; nothing registers itself on import. The undo
  conformance run moved with it; its subject is in `tom_forge_md_editor_testing`.
- Depends on `tom_forge_shared_ui`.

## 0.1.0

- `ForgeMdEditor` and its editor type `forgeMarkdownEditorType`, moved out of
  `tom_forge_code_editors` with their history. The adapter is built on the
  Forge kit instead of the panel shell: it takes a `ForgeKitModule` (and
  optionally the `ForgeKitApi`) where it took the shell's `ForgeModule`, and
  its type is the kit's `ForgeKitEditorType`.
