// Every test of the package runs on its own texts
// (lib/resources/tom_forge_plain_text_editor_en.json), mounted under the
// package's name as an application mounts it (the workspace guideline
// i18n.md section 7); the tests make the editors in that scope. A test that
// installs texts of its own replaces them for itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_plain_text_editor');
  // The text editor it shows, under its package's name, where the adapter
  // constructs it (TomFileEditorTexts.atRoot).
  final editor = PackageTexts.load(
    'tom_file_editors',
    packageRoot: '../../modules/tom_file_editors',
  );
  // The file frame above it (tom_file_session_ui), read at the root.
  final frame = PackageTexts.load(
    'tom_file_session_ui',
    packageRoot: '../../modules/tom_file_session_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), editor.mountedAt(), frame.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
