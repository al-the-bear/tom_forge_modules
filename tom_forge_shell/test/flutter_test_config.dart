// Every test of the shell runs on the shell's own texts
// (lib/resources/tom_forge_shell_en.json), as the workspace guideline
// i18n.md section 7 asks: installed before each test under the package's
// name, the scope the tests construct the shell's module in (Forge's i18n
// page, Tests). A test that installs texts of its own replaces them for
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
  // The kit's libraries, each at the root under its package name, as every
  // application mounts them: the shell shows their texts (the menus' titles,
  // the configuration tiles, the shared widgets).
  final kit = [
    for (final library in const [
      'tom_forge_core',
      'tom_forge_kit',
      'tom_forge_shared_ui',
      'tom_editors_shared',
      'tom_configuration_ui',
    ])
      PackageTexts.load(library, packageRoot: '../$library').mountedAt(),
  ];
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), plainText.mountedAt(), ...kit]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
