// `flutter test` runs `testExecutable` before every suite of this package.
//
// The Forge libraries whose fixed wordings this package's widgets show are
// installed before each test, each mounted at the root under its package
// name, as every application mounts them (the workspace guideline i18n.md
// section 4.5: tom_forge_shared_ui, tom_forge_kit, tom_forge_core, tom_editors_shared). A test that installs its own texts
// replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = [
    PackageTexts.load(
      'tom_forge_shared_ui',
      packageRoot: '../tom_forge_shared_ui',
    ),
    PackageTexts.load('tom_forge_kit', packageRoot: '../tom_forge_kit'),
    PackageTexts.load('tom_forge_core', packageRoot: '../tom_forge_core'),
    PackageTexts.load(
      'tom_editors_shared',
      packageRoot: '../tom_editors_shared',
    ),
    // The widget libraries it re-exports (the file frame, the controls),
    // which read their words at the root under their names.
    PackageTexts.load(
      'tom_file_session_ui',
      packageRoot: '../../modules/tom_file_session_ui',
    ),
    PackageTexts.load(
      'tom_ui_controls',
      packageRoot: '../../modules/tom_ui_controls',
    ),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
