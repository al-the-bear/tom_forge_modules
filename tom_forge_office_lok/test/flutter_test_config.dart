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
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        shell.mountedAt(''),
        shell.mountedAt('shell'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
