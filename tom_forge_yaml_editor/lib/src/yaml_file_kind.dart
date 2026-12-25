import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'yaml_file_editor.dart';

/// The YAML file kind: `.yaml` and `.yml` files in [ForgeYamlFileEditor],
/// each over the [ForgeFileSession] the module that opens it makes.
///
/// Each call makes a new kind in the current scope, where its name is read,
/// its choice is graded (`editors.yamlEditor`, the editor type's element)
/// and its editors run: an application calls it in the scope it mounts this
/// package under (by default the package name, `tom_forge_yaml_editor`),
/// takes it with the other kinds it opens files with and hands them to its
/// file module (Tom Forge: `ForgeFileEditorsModule`'s
/// [ForgeFileKindRegistry]); importing this package registers nothing. A
/// module that edits todo files (`*.todo.yaml`) asks its own kind first.
ForgeKitFileKind forgeYamlFileKind() {
  final textScope = ForgeTextScope();
  return ForgeKitFileKind(
    id: 'yaml',
    label: const ForgeText.id('editors.yamlEditor.title'),
    icon: Icons.data_object,
    extensions: const ['yaml', 'yml'],
    textScope: textScope,
    create: (request) => ForgeYamlFileEditor(
      session: request.session,
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
