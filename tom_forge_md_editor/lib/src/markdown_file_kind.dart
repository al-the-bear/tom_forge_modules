import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'markdown_file_editor.dart';

/// The Markdown file kind: `.md` and `.markdown` files in
/// [ForgeMarkdownFileEditor], each over the [ForgeFileSession] the module
/// that opens it makes.
///
/// Each call makes a new kind in the current scope, where its name is read,
/// its choice is graded (`editors.markdownEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_md_editor`),
/// takes it with the other kinds it opens files with and hands them to its
/// file module (Tom Forge: `ForgeFileEditorsModule`'s
/// [ForgeFileKindRegistry]); importing this package registers nothing.
ForgeKitFileKind forgeMarkdownFileKind() {
  final textScope = ForgeTextScope();
  return ForgeKitFileKind(
    id: 'markdown',
    label: const ForgeText.id('editors.markdownEditor.title'),
    icon: Icons.description_outlined,
    extensions: const ['md', 'markdown'],
    textScope: textScope,
    create: (request) => ForgeMarkdownFileEditor(
      session: request.session,
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
