// Every test of the package runs on its own texts
// (lib/resources/tom_forge_agentic_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7); the tests construct the module in that scope. A test that
// installs texts of its own replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_agentic');
  // The views it shows (tom_agentic_ui), which read their words under the
  // package's scope at the root when built outside one of theirs.
  final views = PackageTexts.load(
    'tom_agentic_ui',
    packageRoot: '../../modules/tom_agentic_ui',
  );
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), views.mountedAt()])));
  tearDown(clearTexts);
  await testMain();
}
