// `flutter test` runs `testExecutable` before every suite of this package.
//
// The board (tom_board_ui), the calendar (tom_calendar_ui), the contacts
// (tom_contacts_ui), the checklist (tom_todo_ui), the editor (tom_rich_text_editor) and the grid (tom_sheet_ui),
// with the Webwork bindings that carry texts of their own, read their texts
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
  'tom_calendar_ui',
  // The contacts section's list, view and editor (D41 §7).
  'tom_contacts_ui',
  'tom_todo_ui',
  'tom_rich_text_editor',
  'tom_webwork_documents',
  'tom_sheet_ui',
  'tom_webwork_spreadsheets',
  'tom_annotations_ui',
  // The shell's key and token prompts, its sync line and merge view, where
  // a print job went, and the AI trail.
  'tom_credentials_ui',
  'tom_sync_ui',
  'tom_host_ui',
  'tom_ai_trail_ui',
  'tom_webwork_ui',
  // The script editor (D33 §3).
  'tom_dart_editor',
  // The Webwork packages whose text references the views show, mounted
  // under their names as every root mounts them.
  'tom_webwork_core',
  'tom_webwork_export',
  'tom_webwork_structure',
  'tom_webwork_scripts',
];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final packages = tomResolvedPackages('tom_webwork_views');
  final texts = [
    for (final module in _modules)
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts({for (final t in texts) ...t.mountedAt()}));
  tearDown(clearTexts);
  await testMain();
}
