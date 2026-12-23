// Every test of the package runs on its own texts
// (lib/resources/tom_forge_dart_editor_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7); the tests construct the editor type and the editors in that
// scope. The editor's texts are mounted below it, where the adapter
// constructs the editor (`tom_forge_dart_editor.tom_dart_editor`). A test
// that installs texts of its own replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_dart_editor');
  // The editor is a sibling package (a path dependency).
  final editor = PackageTexts.load(
    'tom_dart_editor',
    packageRoot: '../tom_dart_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        editor.mountedAt('tom_forge_dart_editor.tom_dart_editor'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
