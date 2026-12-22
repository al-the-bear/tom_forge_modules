import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The editor's texts at the root and under its name, as the applications
/// mount it; the plugin's below each (`<editor scope>.tom_md_mermaid`), where
/// `MdEditorTexts.forPackage` reads them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final editor = PackageTexts.load(
    'tom_md_editor',
    packageRoot: '../tom_md_editor',
  );
  final plugin = PackageTexts.load('tom_md_mermaid');
  setUp(
    () => installTexts(
      mergeTexts([
        editor.block,
        editor.mountedAt(),
        plugin.mountedAt(),
        plugin.mountedAt('tom_md_editor.tom_md_mermaid'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
