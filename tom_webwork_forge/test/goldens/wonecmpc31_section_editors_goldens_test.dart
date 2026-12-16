/// wonecmpc31 golden — D37 §2.3: a Webwork section as a Forge tab of its own
/// in a panel application, the whole window held to the contrast rule.
/// Baselined on macOS (`macos/`); CI's `:ui` stage runs it by the `golden` tag.
@Tags(['golden'])
@Timeout(Duration(minutes: 5))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_ui_testing/tom_ui_testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import '../support/wonecmpc31_hosting.dart';

void main() {
  group('WONECMPC31-G goldens', () {
    setUpAll(() async {
      await loadTomGoldenFonts();
      useTomTestlogComparator(
        'test/goldens/wonecmpc31_section_editors_goldens_test.dart',
      );
    });

    tomGoldenTestWidgets(
      'WONECMPC31-G1: a Webwork section as a Forge tab of its own in a panel '
          'application [1104]',
      'wonecmpc31_section_tab',
      (tester) async {
        final hosted = Wonecmpc31Hosted.create(tester);
        await tester.pumpWidget(hosted.widget());
        await tester.pumpAndSettle();
        await hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text);
        await tester.pumpAndSettle();
        // The whole Forge window: Forge's chrome is held to the contrast
        // rule too (qim_none-7, tom_forge quest). Its disabled toolbar
        // buttons are exempt, as WCAG exempts inactive components — and the
        // harness says that is why they were skipped.
        final window = find.byType(ForgeShellScaffold);
        final scan = tomContrastScan(tester, window);
        expect(scan.findings, isEmpty, reason: scan.findings.join('\n'));
        expect(
          scan.exempted,
          isNotEmpty,
          reason: 'the toolbar\'s disabled buttons are on show',
        );
        for (final skipped in scan.exempted) {
          expect(skipped.reason, tomContrastDisabled, reason: '$skipped');
        }
        await expectTomShot(
          tester,
          shot: window,
          content: find.byType(WebworkSectionEditor),
          marker: 'Ships come in at dawn.',
          reason: 'the section body is drawn in its Forge tab',
          path: 'macos/wonecmpc31_section_tab.png',
        );
        await hosted.close(tester);
      },
    );
  });
}
