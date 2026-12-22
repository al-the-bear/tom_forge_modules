// `flutter test` runs `testExecutable` before every suite of this package.
//
// The board (tom_board_ui) and the checklist (tom_todo_ui) read their texts
// by id under the scope they are constructed in, their package names, where
// the roots mount them. Their texts are installed before each test, as an
// application installs its assembled file before the first widget (the
// workspace guideline i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

/// The modules whose components this package's tests construct.
const _modules = ['tom_board_ui', 'tom_todo_ui', 'tom_annotations_ui'];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_todos');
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
    for (final module in _modules)
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
