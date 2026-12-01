import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

import 'forge_md_editor.dart';
import 'md_editor_configuration.dart';

/// The Markdown editor type: `.md` and `.markdown` files in [ForgeMdEditor].
///
/// Each call makes a new type in the current scope, where its texts are
/// read, it is graded (`editors.mdEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_md_editor`) and takes it with the
/// other editor types it opens files with (the panel shell:
/// `ForgeShellComponents(editorTypes: [...])`).
ForgeKitEditorType forgeMarkdownEditorType() {
  final textScope = ForgeTextScope();
  return ForgeKitEditorType(
    id: 'md',
    label: const ForgeText.id('editors.mdEditor.title'),
    description: const ForgeText.id('editors.mdEditor.description'),
    extensions: const ['md', 'markdown'],
    actionDescriptors: MdEditorActions.descriptors,
    configuration: ForgeMarkdownEditorConfiguration.description,
    textScope: textScope,
    create: (request) => ForgeMdEditor(
      controller: MdEditorController(
        initialMarkdown: request.content,
        uri: request.uri,
      ),
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
