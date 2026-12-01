// Every test of the package runs on its own texts
// (lib/resources/tom_forge_yaml_editor_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7); the tests construct the editor type, the file kind and the
// editors in that scope. A test that installs texts of its own replaces them
// for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_yaml_editor');
  setUp(texts.install);
  tearDown(clearTexts);
  await testMain();
}
