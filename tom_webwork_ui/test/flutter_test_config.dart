// `flutter test` runs `testExecutable` before every suite of this package.
//
// This package's own texts (the attachment view and the drop target, read
// under the scope tom_webwork_ui) are installed, and so are its modules'.
// The formatting group is tom_rich_text_editor's tool bar, and the storage
// dialogs are tom_storage_ui's; both read their texts by id under the scope
// they are constructed in, the module's name, where the roots mount them.
// Their texts are installed before each test, as an
// application installs its assembled file before the first widget (the
// workspace guideline i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_ui');
  final texts = [
    // This package's own: the attachment view and the drop target.
    PackageTexts.load('tom_webwork_ui'),
    for (final module in [
      'tom_rich_text_editor',
      'tom_storage_ui',
      'tom_annotations_ui',
    ])
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
