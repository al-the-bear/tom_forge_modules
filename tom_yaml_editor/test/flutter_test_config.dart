import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts, mounted under its name as the applications mount
/// them (the texts and grades tests construct the editor there), and also at
/// the root, for the suites that construct the editor as it is.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_yaml_editor');
  // The source view's find bar (tom_file_editors), made in its package's
  // scope at the root.
  final fileEditors = PackageTexts.load(
    'tom_file_editors',
    packageRoot: '../../modules/tom_file_editors',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), texts.block, fileEditors.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
