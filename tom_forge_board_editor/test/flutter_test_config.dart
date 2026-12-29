import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_board_editor');
  // The board, below the adapter that constructs it.
  final board = PackageTexts.load(
    'tom_board_ui',
    packageRoot: '../../modules/tom_board_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        board.mountedAt('tom_forge_board_editor.tom_board_ui'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
