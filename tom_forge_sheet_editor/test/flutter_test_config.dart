import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_sheet_editor');
  // The grid, below the adapter that constructs it.
  final grid = PackageTexts.load(
    'tom_sheet_ui',
    packageRoot: '../../modules/tom_sheet_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        grid.mountedAt('tom_forge_sheet_editor.tom_sheet_ui'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
