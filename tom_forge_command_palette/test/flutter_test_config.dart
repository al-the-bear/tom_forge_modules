// Every test of the package runs on its own texts
// (lib/resources/tom_forge_command_palette_en.json), as the workspace guideline i18n.md
// section 7 asks: installed before each test at the root scope (a module
// constructed as it is) and under the package's name (one mounted as an
// application mounts it). A test that installs texts of its own replaces
// them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_command_palette');
  setUp(
    () => installTexts(mergeTexts([texts.mountedAt(''), texts.mountedAt()])),
  );
  tearDown(clearTexts);
  await testMain();
}
