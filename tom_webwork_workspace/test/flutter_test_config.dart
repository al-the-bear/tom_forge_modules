// `flutter test` runs `testExecutable` before every suite of this package.
//
// The board (tom_board_ui) and the checklist (tom_todo_ui) read their texts
// by id under the scope they are constructed in, their package names, where
// the roots mount them. Their texts are installed before each test, as an
// application installs its assembled file before the first widget (the
// workspace guideline i18n.md, sections 7 and 8).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_test_support/licence_audit.dart' show tomResolvedPackages;

/// The modules whose components this package's tests construct.
const _modules = [
  'tom_board_ui',
  'tom_todo_ui',
  'tom_rich_text_editor',
  'tom_forge_quest_view',
  // The YAML and Markdown file tabs' editors, and the text and `.env`
  // editors, find bar and renderer of tom_file_editors.
  'tom_yaml_editor',
  'tom_md_editor',
  'tom_file_editors',
  // The built-in filter presets' names and the editing session's messages.
  'tom_file_session',
  // The Webwork packages whose text references the views show, mounted
  // under their names as every root mounts them.
  'tom_webwork_core',
  'tom_webwork_export',
  'tom_webwork_structure',
  'tom_webwork_scripts',
  // The kit's file panel of an office file or a PDF (07_woneb19).
  'tom_webwork_ui',
];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_workspace');
  final texts = [
    for (final module in _modules)
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
