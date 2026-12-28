// `flutter test` runs `testExecutable` before every suite of this package:
// the script editor (tom_dart_editor) and the shell it is supplied to read
// their texts by id under their package names, where the roots mount them,
// so their texts are installed before each test, as an application installs
// its assembled file before the first widget (the workspace guideline
// i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

/// The packages whose components this package's tests construct.
const _modules = ['tom_dart_editor', 'tom_editors_shared', 'tom_webwork_ui'];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_script_editor');
  final texts = [
    for (final module in _modules)
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
