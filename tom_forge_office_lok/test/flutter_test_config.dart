// Every test of the package runs on its own texts
// (lib/resources/tom_forge_office_lok_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7), and on the panel shell's, which the suites show (the
// External Tools row): at the root scope (a shell module constructed as it
// is) and under `shell` (one mounted as an application mounts it). A test
// that installs texts of its own replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_office_lok');
  final shell = PackageTexts.load(
    'tom_forge_shell',
    packageRoot: '../tom_forge_shell',
  );
  // The editor it hosts, under its package's name at the root, where it
  // reads its words when built outside a scope of its own.
  final editor = PackageTexts.load(
    'tom_office_editor',
    packageRoot: '../../modules/tom_office_editor',
  );
  // The install help (tom_tool_installer_ui), which the editor's detection
  // view and the External Tools row show.
  final installer = PackageTexts.load(
    'tom_tool_installer_ui',
    packageRoot: '../../modules/tom_tool_installer_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        editor.mountedAt(),
        installer.mountedAt(),
        shell.mountedAt(''),
        shell.mountedAt('shell'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
