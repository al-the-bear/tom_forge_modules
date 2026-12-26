// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8): the attachment view's two actions,
// the section editors (`editors.<type>Editor`), the areas and the Documents
// area's tabs (`tabs.*`) and the status line's fields (`status.*`) are
// declared in
// lib/resources/tom_webwork_ui_auth.json.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show forgeConfigurationAuthIds;
import 'package:tom_webwork_testkit/text_coverage.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

void main() {
  test('authorization declarations and code agree', () {
    // The settings groups' elements are data: every description, its
    // sections, groups and settings (D4 §2.1, C17).
    expectWebworkAuthCoverage(
      'tom_webwork_ui',
      usedIds: [
        for (final description in webworkConfigurationDescriptions)
          ...forgeConfigurationAuthIds(description),
      ],
    );
  });
}
