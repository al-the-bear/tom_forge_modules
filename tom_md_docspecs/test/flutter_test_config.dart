import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The package's texts, mounted below the editor's scope as hosts mount the
/// plugin (`tom_md_editor.tom_md_docspecs`), and the editor's own texts at
/// `tom_md_editor`, for the suites that build the package's widgets inside
/// an editor.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_md_docspecs');
  final editor = PackageTexts.load(
    'tom_md_editor',
    packageRoot: '../tom_md_editor',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt('tom_md_editor.tom_md_docspecs'),
        editor.mountedAt(),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
