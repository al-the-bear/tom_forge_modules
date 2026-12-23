import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// This package's texts under its name, and the editor's (`tom_yaml_editor`)
/// below them, where the adapter constructs the editor and Tom Forge's hosts
/// mount it (`tom_forge_yaml_editor.tom_yaml_editor`).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_yaml_editor');
  // The editor is a sibling package (a path dependency).
  final editor = PackageTexts.load(
    'tom_yaml_editor',
    packageRoot: '../tom_yaml_editor',
  );
  // The source view's find bar (tom_file_editors), made in its package's
  // scope at the root.
  final fileEditors = PackageTexts.load(
    'tom_file_editors',
    packageRoot: '../../modules/tom_file_editors',
  );
  // The file frame above the editor (tom_file_session_ui), read at the root.
  final frame = PackageTexts.load(
    'tom_file_session_ui',
    packageRoot: '../../modules/tom_file_session_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        editor.mountedAt('tom_forge_yaml_editor.tom_yaml_editor'),
        fileEditors.mountedAt(),
        frame.mountedAt(),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
