# Changelog

## 0.2.0

- The editor and its action descriptors are made below the adapter's scope, where Tom Forge's hosts mount `tom_yaml_editor` (`<adapter scope>.tom_yaml_editor`, `forgeYamlEditorScoped`), so every copy of the adapter carries the editor's words and grades.

- **Read-only by authorization:** while `authorizationReadOnly` is set the
  editor hands `YamlSchemaEditor` `readOnly` and the not-permitted tooltip,
  refuses every action that changes or saves the document (adding and
  removing keys are its `ownEditingActionIds`), reports
  `capabilities.isReadOnly` and a state that is not editable and has no
  undo or redo; `ForgeYamlFileEditor` does not save. Expanding, collapsing,
  copying and finding keep working.
- **Texts and authorization in the package's resource files**
  (`lib/resources/tom_forge_yaml_editor_en.json`, `tom_forge_yaml_editor_auth.json`): the editor's
  name and purpose, its title without a file and the settings page's
  titles and labels, read by ids (no English in the code); the editor and
  every element of the settings page declared.
- **`forgeYamlEditorType()` and `forgeYamlFileKind()`** are functions that make the type and the kind in
  the scope they are called in, where their texts are read and the editor is
  graded; an application calls them in the scope it mounts the package
  under (its package name). The top-level constants are gone. The editor
  takes the type's `textScope`.
- `ForgeYamlEditorConfiguration`: the YAML editor's options as a
  configuration description (the shared text settings, tree and structure,
  the JSON Schema folder, layout), given to `forgeYamlEditorType.configuration`;
  the panel shell shows it as the *YAML Editor* section in place of its
  hand-written one, same keys and defaults.
- `forgeYamlEditorType` carries the editor's own actions
  (`ForgeKitEditorType.actionDescriptors`: `YamlEditorActions.descriptors`, now
  the editor package's), which the panel shell lists before an editor is
  open.
- The YAML file kind `forgeYamlFileKind` (a `ForgeKitFileKind`) and its editor
  `ForgeYamlFileEditor`, moved here from `tom_forge_file_editors`: the editor
  over a `ForgeFileSession`, bound through the kit's `ForgeSessionFile` and
  framed by `tom_forge_shared_ui`'s `ForgeSessionFileFrame`, now also taking
  the application's `ForgeKitApi` (`api:`). An application registers the
  kind with its file module; nothing registers itself on import. The undo
  conformance run moved with it; its subject is in `tom_forge_yaml_editor_testing`.
- Depends on `tom_forge_shared_ui`.

## 0.1.0

- `ForgeYamlEditor` and its editor type `forgeYamlEditorType`, moved out of
  `tom_forge_code_editors` with their history. The adapter is built on the
  Forge kit instead of the panel shell: it takes a `ForgeKitModule` (and
  optionally the `ForgeKitApi`) where it took the shell's `ForgeModule`, and
  its type is the kit's `ForgeKitEditorType`.
