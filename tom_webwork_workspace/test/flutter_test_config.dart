// `flutter test` runs `testExecutable` before every suite of this package.
//
// The board is tom_board_ui's widget, which reads its texts by id under the
// scope it is constructed in (`tom_board_ui`, where the roots mount it). Its
// texts are installed before each test, as an application installs its
// assembled file before the first widget (the workspace guideline i18n.md,
// sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final board = PackageTexts.load(
    'tom_board_ui',
    packageRoot: tomResolvedPackages(
      'tom_webwork_workspace',
    )['tom_board_ui']!.path,
  );
  setUp(board.install);
  tearDown(clearTexts);
  await testMain();
}
