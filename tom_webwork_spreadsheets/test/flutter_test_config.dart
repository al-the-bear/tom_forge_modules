// `flutter test` runs `testExecutable` before every suite of this package.
//
// The grid (tom_sheet_ui) and this package's binding read their texts by id
// under the scope they are constructed in, their package names, where the
// roots mount them. Both are installed before each test, as an application
// installs its assembled file before the first widget (the workspace
// guideline i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_spreadsheets');
  final texts = [
    // The Webwork packages whose text references this package's widgets
    // show, mounted under their names as every root mounts them.
    PackageTexts.load(
      'tom_webwork_core',
      packageRoot: packages['tom_webwork_core']!.path,
    ),
    PackageTexts.load(
      'tom_webwork_structure',
      packageRoot: packages['tom_webwork_structure']!.path,
    ),
    PackageTexts.load('tom_webwork_spreadsheets'),
    PackageTexts.load(
      'tom_sheet_ui',
      packageRoot: packages['tom_sheet_ui']!.path,
    ),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
