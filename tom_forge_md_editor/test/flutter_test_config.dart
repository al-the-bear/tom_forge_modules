// Every test of the package runs on its own texts
// (lib/resources/tom_forge_md_editor_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7); the tests construct the editor type, the file kind and the
// editors in that scope. The editor's texts are mounted below it, where the
// adapter constructs the editor (`tom_forge_md_editor.tom_md_editor`), and
// its plugins' below the editor's. A test that installs texts of its own
// replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _editorScope = 'tom_forge_md_editor.tom_md_editor';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_md_editor');
  // The editor and its plugins are sibling packages (path dependencies).
  final editor = PackageTexts.load(
    'tom_md_editor',
    packageRoot: '../tom_md_editor',
  );
  final plugins = [
    for (final plugin in const [
      'tom_md_mermaid',
      'tom_md_math',
      'tom_md_docspecs',
    ])
      PackageTexts.load(plugin, packageRoot: '../$plugin'),
  ];
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        editor.mountedAt(_editorScope),
        for (final plugin in plugins)
          plugin.mountedAt('$_editorScope.${plugin.packageName}'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
