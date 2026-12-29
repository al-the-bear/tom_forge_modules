// `flutter test` runs `testExecutable` before every suite of this package.
//
// This package's own texts (the attachment view and the drop target, read
// under the scope tom_webwork_ui) are installed, and so are its modules'.
// The formatting group is tom_rich_text_editor's tool bar, the storage
// dialogs are tom_storage_ui's, the key, token and sign-in dialogs
// tom_credentials_ui's, the sync line and the merge view tom_sync_ui's, and
// where a print job went tom_host_ui's, the AI trail tom_ai_trail_ui's, the
// AI server install's words tom_tool_installer_ui's; they read their texts by
// id under the scope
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
    // The Webwork packages whose text references this package's widgets
    // show, mounted under their names as every root mounts them.
    PackageTexts.load(
      'tom_webwork_core',
      packageRoot: packages['tom_webwork_core']!.path,
    ),
    PackageTexts.load(
      'tom_webwork_export',
      packageRoot: packages['tom_webwork_export']!.path,
    ),
    PackageTexts.load(
      'tom_webwork_structure',
      packageRoot: packages['tom_webwork_structure']!.path,
    ),
    PackageTexts.load(
      'tom_webwork_scripts',
      packageRoot: packages['tom_webwork_scripts']!.path,
    ),
    // This package's own: the attachment view and the drop target.
    PackageTexts.load('tom_webwork_ui'),
    for (final module in [
      'tom_rich_text_editor',
      'tom_storage_ui',
      'tom_annotations_ui',
      'tom_credentials_ui',
      'tom_sync_ui',
      'tom_host_ui',
      'tom_ai_trail_ui',
      // The AI server install's messages, the Node search's account and the
      // AI gate's reasons.
      'tom_tool_installer_ui',
      // The calendar model under them, which says its own sentences.
      'tom_calendar_model',
      // The generic item view All fields opens.
      'tom_todo_ui',
      // The contact list, view, editor and import review of the contacts
      // section (D41 §7).
      'tom_contacts_ui',
      // The area layout the frame runs on, and the Forge libraries it draws
      // with (read at the root under their names).
      'tom_area_layout',
      'tom_forge_shared_ui',
      'tom_forge_kit',
      'tom_forge_core',
      // The bottom panel's Problems and Output tabs: the kit's views.
      'tom_forge_problems_view',
      'tom_forge_output_view',
    ])
      PackageTexts.load(module, packageRoot: packages[module]!.path),
  ];
  setUp(() => installTexts(mergeTexts([for (final t in texts) t.mountedAt()])));
  tearDown(clearTexts);
  await testMain();
}
