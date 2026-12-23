import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The Dart editor's texts at the root, where a suite constructs the
/// summary-backed editors as they are and the editor inside them reads them
/// (this package has no texts of its own), and under `tom_dart_editor`, where
/// Webwork constructs them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final editor = PackageTexts.load(
    'tom_dart_editor',
    packageRoot: '../tom_dart_editor',
  );
  setUp(() => installTexts(mergeTexts([editor.block, editor.mountedAt()])));
  tearDown(clearTexts);
  await testMain();
}
