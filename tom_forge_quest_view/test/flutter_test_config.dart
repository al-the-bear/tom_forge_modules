// Every test of the package runs on its own texts
// (lib/resources/tom_forge_quest_view_en.json), as the workspace guideline
// i18n.md section 7 asks: installed before each test under the package's
// name, the scope the package's tests construct the view in. The Todos
// tab's checklist (tom_todo_ui) reads its texts under its own package name,
// where an application mounts it.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_forge_quest_view');
  final texts = [
    PackageTexts.load('tom_forge_quest_view'),
    PackageTexts.load(
      'tom_todo_ui',
      packageRoot: packages['tom_todo_ui']!.path,
    ),
    // The rendered log's renderer.
    PackageTexts.load(
      'tom_file_editors',
      packageRoot: packages['tom_file_editors']!.path,
    ),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
