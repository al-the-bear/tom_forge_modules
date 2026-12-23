// Every test of the package runs on its own texts
// (lib/resources/tom_forge_office_zetaoffice_en.json), mounted under the package's
// name as an application mounts it (the workspace guideline i18n.md
// section 7). A test that installs texts of its own replaces them for
// itself.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_office_zetaoffice');
  // The components it hosts, each under its package's name at the root,
  // where they read their words when built outside a scope of theirs.
  final view = PackageTexts.load(
    'tom_office_zetaoffice',
    packageRoot: '../../modules/tom_office_zetaoffice',
  );
  setUp(() => installTexts(mergeTexts([texts.mountedAt(), view.mountedAt()])));
  tearDown(clearTexts);
  await testMain();
}
