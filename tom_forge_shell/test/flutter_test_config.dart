// Every test of the shell runs on the shell's own texts
// (lib/resources/tom_forge_shell_en.json), as the workspace guideline
// i18n.md section 7 asks: installed before each test under the two scopes
// the tests construct the shell's module in — the root scope (a module
// constructed as it is) and `shell` (a module mounted as an application
// mounts it). A test that installs texts of its own replaces them for
// itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_shell');
  // The plain-text editor's, under its package's name, where the shell makes
  // its text editors.
  final plainText = PackageTexts.load(
    'tom_forge_plain_text_editor',
    packageRoot: '../tom_forge_plain_text_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(''),
        texts.mountedAt('shell'),
        plainText.mountedAt(),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
