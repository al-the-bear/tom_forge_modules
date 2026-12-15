// `flutter test` runs `testExecutable` before every suite of this package.
//
// The formatting group is tom_rich_text_editor's tool bar, which reads its
// texts by id under the scope it is constructed in, the module's name, where
// the roots mount it. Its texts are installed before each test, as an
// application installs its assembled file before the first widget (the
// workspace guideline i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_ui');
  final texts = PackageTexts.load(
    'tom_rich_text_editor',
    packageRoot: packages['tom_rich_text_editor']!.path,
  );
  setUp(() => installTexts(texts.mountedAt()));
  tearDown(clearTexts);
  await testMain();
}
