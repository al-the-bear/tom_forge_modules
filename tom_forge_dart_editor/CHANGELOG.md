# Changelog

## 0.2.0

- The Dart editor and its action descriptors are made below the adapter's scope, where Tom Forge's hosts mount `tom_dart_editor` (`<adapter scope>.tom_dart_editor`, `forgeDartEditorScoped`), so every copy of the adapter carries the editor's words and grades.

- **Read-only by authorization:** while `authorizationReadOnly` is set the
  code field takes no typing, no completion is offered or inserted, undo,
  redo, cut, paste, the line actions and completion are refused (the action
  bar shows them not permitted; completion is named in
  `ownEditingActionIds`), `capabilities.isReadOnly` is true and the API's
  edits change nothing (`replaceAll` returns 0). Diagnostics and their
  tooltips, selecting, copying, finding, scrolling and the API reference keep
  working; when the value is false again, editing works again.
- `isActionEnabled` answers the Dart actions (completion, the API reference)
  from the code view instead of always false; `insertText` keeps its insert
  point inside the code.

- **Texts and authorization in the package's resource files**
  (`lib/resources/tom_forge_dart_editor_en.json`, `tom_forge_dart_editor_auth.json`): the editor's
  name and purpose, its title without a file and the settings page's
  titles and labels, read by ids (no English in the code); the editor and
  every element of the settings page declared.
- **`forgeDartEditorType()`** are functions that make the type in
  the scope they are called in, where their texts are read and the editor is
  graded; an application calls them in the scope it mounts the package
  under (its package name). The top-level constants are gone. The editor
  takes the type's `textScope`.
- `ForgeDartEditorConfiguration`: the Dart editor's options as a
  configuration description (the shared text settings, toolbar,
  autocompletion, diagnostics, toolbar buttons), given to
  `forgeDartEditorType.configuration`; the panel shell shows it as the *Dart
  Editor* section in place of its hand-written one, same keys and defaults.
- `forgeDartEditorType` carries the editor's own actions
  (`ForgeKitEditorType.actionDescriptors`: `DartEditorActions.descriptors`, now
  the editor package's), which the panel shell lists before an editor is
  open.
- The analysis comes from the Dart editor's plugin `tom_dart_analysis`
  (`SummaryBackedDartAnalysisAdapter`, and `DartSyntaxHighlighter`, given to
  the editor as its highlighter), so Forge's Dart editing is as before:
  summary-backed diagnostics and completions, semantic highlighting.

## 0.1.0

- `ForgeDartEditor` and its editor type `forgeDartEditorType`, moved out of
  `tom_forge_code_editors` with their history. The adapter is built on the
  Forge kit instead of the panel shell: it takes a `ForgeKitModule` (and
  optionally the `ForgeKitApi`) where it took the shell's `ForgeModule`, and
  its type is the kit's `ForgeKitEditorType`.
- `DartOutlineProvider`, and `ForgeDartSummariesByHost`, where the Dart
  editors of a host read their analysis summaries.
