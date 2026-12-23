// Every test of the package runs on its own texts
// (lib/resources/tom_forge_pdf_pdfium_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7). A test that installs texts of its own replaces them for
// itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_pdf_pdfium');
  // The components it hosts, each under its package's name at the root,
  // where they read their words when built outside a scope of theirs.
  final editor = PackageTexts.load(
    'tom_pdf_editor',
    packageRoot: '../../modules/tom_pdf_editor',
  );
  final engine = PackageTexts.load(
    'tom_pdf_pdfium',
    packageRoot: '../../modules/tom_pdf_pdfium',
  );
  setUp(
    () => installTexts(
      mergeTexts([texts.mountedAt(), editor.mountedAt(), engine.mountedAt()]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
