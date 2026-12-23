import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_yaml_editor/tom_yaml_editor.dart';

import 'forge_yaml_editor.dart';
import 'yaml_editor_configuration.dart';

/// The YAML editor type: `.yaml` and `.yml` files in [ForgeYamlEditor].
///
/// Each call makes a new type in the current scope, where its texts are
/// read, it is graded (`editors.yamlEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_yaml_editor`) and takes it with the
/// other editor types it opens files with (the panel shell:
/// `ForgeShellComponents(editorTypes: [...])`).
ForgeKitEditorType forgeYamlEditorType() {
  final textScope = ForgeTextScope();
  return ForgeKitEditorType(
    id: 'yaml',
    label: const ForgeText.id('editors.yamlEditor.title'),
    description: const ForgeText.id('editors.yamlEditor.description'),
    extensions: const ['yaml', 'yml'],
    // The editor's own words, below this package's scope (where the
    // applications mount tom_yaml_editor: `<this scope>.tom_yaml_editor`).
    actionDescriptors: forgeYamlEditorScoped(
      textScope,
      () => YamlEditorActions.descriptors,
    ),
    configuration: ForgeYamlEditorConfiguration.description,
    textScope: textScope,
    create: (request) => ForgeYamlEditor(
      controller: YamlEditorController(
        initialYaml: request.content,
        uri: request.uri,
      ),
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
