/// wonecmpc30 goldens — D37 §2: the Webwork full-screen application in Forge,
/// a text section open, light and dark. Baselined on macOS (`macos/`); CI's
/// `:ui` stage runs them by the `golden` tag.
@Tags(['golden'])
@Timeout(Duration(minutes: 5))
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_ui_testing/tom_ui_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import '../support/wonecmpc30_hosting.dart';

void main() {
  group('WONECMPC30-G goldens of the hosted form', () {
    setUpAll(() async {
      await loadTomGoldenFonts();
      useTomTestlogComparator(
        'test/goldens/wonecmpc30_webwork_application_goldens_test.dart',
      );
    });

    for (final brightness in Brightness.values) {
      final name = 'wonecmpc30_webwork_application_${brightness.name}';
      tomGoldenTestWidgets(
        'WONECMPC30-G-${brightness.name}: the Webwork full-screen application '
        'in Forge, a text section open [1104]',
        name,
        (tester) async {
          final hosted = Wonecmpc30Hosted.create(tester);
          await tester.pumpWidget(hosted.widget());
          hosted.shell.applications.activate(webworkApplicationId);
          hosted.app.preferences.adopt(
            hosted.app.preferences.preferences.copyWith(
              themeMode: brightness == Brightness.dark
                  ? WebworkThemeMode.dark
                  : WebworkThemeMode.light,
            ),
          );
          hosted.open();
          hosted.app.workspace.openSection(
            locator: wonecmpc30Locator,
            sectionId: wonecmpc30Text,
          );
          await tester.pumpAndSettle();
          await expectTomShot(
            tester,
            shot: wonecmpc30Application,
            content: find.byType(WebworkSectionEditor),
            marker: 'Roses by the south wall.',
            reason: 'the section body is drawn in the hosted shell',
            path: 'macos/$name.png',
          );
          await hosted.close(tester);
        },
      );
    }
  });
}
