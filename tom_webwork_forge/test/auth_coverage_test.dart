// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8): the module's actions (their
// titles' elements), views, editors and settings panel are declared in
// lib/resources/tom_webwork_forge_auth.json, and nothing declared is unused.
// The ids of the views, the editors and the settings panel are built from
// the ids the module registers them with, so they are passed as used ids.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart'
    show forgeConfigurationAuthId, forgeEditorAuthId, forgeViewAuthId;
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectWebworkAuthCoverage(
      'tom_webwork_forge',
      usedIds: [
        for (final id in WebworkForgeModule.viewIds) forgeViewAuthId(id),
        forgeEditorAuthId(ForgeWebworkEditor.documentEditorId),
        forgeEditorAuthId(ForgeWebworkEditor.sectionEditorId),
        forgeConfigurationAuthId(WebworkForgeModule.settingsPanelId),
      ],
    );
  });
}
