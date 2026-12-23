// `flutter test` runs `testExecutable` before every suite of this package.
//
// The calendar view (tom_calendar_ui) reads its texts by id under the scope
// it is constructed in, its package name, where the roots mount it. Its texts
// are installed before each test, as an application installs its assembled
// file before the first widget (the workspace guideline i18n.md, sections 7
// and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_calendars');
  final texts = [
    PackageTexts.load(
      'tom_calendar_ui',
      packageRoot: packages['tom_calendar_ui']!.path,
    ),
    // The Webwork package whose text references this package's views show,
    // mounted under its name as every root mounts it.
    PackageTexts.load(
      'tom_webwork_core',
      packageRoot: packages['tom_webwork_core']!.path,
    ),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
