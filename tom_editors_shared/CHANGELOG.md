# Changelog

## Unreleased

- Re-exports `TomUndoStack` (`tom_undo`), the stack every editor's history runs on, so an editor with a history of its own (the sheet, board and contacts adapters) keeps it there without a dependency of its own (tom_forge forgeundo1).

## 0.2.0

- **Texts in the package's resource file** (webwork 05d_woneb4):
  `lib/resources/tom_editors_shared_en.json`, read at the root under
  `tom_editors_shared` (`EditorsSharedText`, `editorsSharedWords`): the
  standard editing actions' labels, descriptions and category, and the
  default undo description `Replace text`. Takes `tom_core_kernel_base`.
- `ForgeAction.label` reads a `ForgeText.library` title at the root when the
  action has no resolver.
- Coverage tests and a `test/flutter_test_config.dart`.

- `ForgeAction.authId` and `ForgeAction.authPath`: the element a policy
  grades the action by (the title's id without its key, or the `authId`);
  `withTextResolver` also binds an action that has only an `authId`.
- `ForgeAction.title` (a `ForgeText`) and `textResolver`: `label` is a getter
  that resolves the title with the resolver when there is one, else the
  label given (now optional); `withTextResolver` binds a resolver.
- **Breaking:** the editor-specific action sets and standalone
  integrations moved into their editors: `MdEditorActions`,
  `MdStandaloneIntegration` and `MdEditorDefaults` to `tom_md_editor`;
  `DartEditorActions`, `DartStandaloneIntegration` and `DartEditorDefaults`
  to `tom_dart_editor`; `YamlEditorActions` to `tom_yaml_editor`. Import them
  from the editor's library. The generic parts stay here
  (`StandardEditingActions`, `BaseStandaloneIntegration`, the descriptors).
- **Breaking:** `TextEditorCore`, `TextEditorTheme` and `TextMarker` /
  `TextMarkerType` are removed. The source editor is `tom_file_editors`'
  `TomTextSource` (look: `TomTextSourceStyle`; markers: `TomTextMarker` /
  `TomTextMarkerSeverity`; the line edits: `TomLineEdits`).

## 0.1.0

- Initial release.
