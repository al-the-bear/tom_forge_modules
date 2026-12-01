// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the views, the
// configuration editor, the settings page and every element of the views a
// user may be kept from are declared in
// lib/resources/tom_website_editor_auth.json, and nothing declared is
// unused. The ids that are data (the views the module binds, the settings
// page, the control panel's command buttons) are named as used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_website_editor/tom_website_editor.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_website_editor',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: [
        // The views the module binds (WebsiteEditorModule.activate).
        'views.previewView',
        'views.controlView',
        'views.contentView',
        'views.structureView',
        ...forgeConfigurationAuthIds(WebsiteEditorConfiguration.description),
        for (final command in canonicalWebsiteCommands) command.tomId,
        WebsiteCommand.customTomId,
      ],
    );
  });
}
