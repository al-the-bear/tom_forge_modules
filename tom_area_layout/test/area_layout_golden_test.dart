// The area layout of the stub application as goldens: the Notes area with
// two panes, a harmonium tab and the bottom panel; and the Board area with
// configuration in the left panel, in the dark theme.
//
// macOS only: the baselines are drawn with macOS's fonts (tom_ui_testing).
// The `golden` tag selects or leaves them (`--tags golden`,
// `--exclude-tags golden`).
@Tags(['golden'])
@TestOn('mac-os')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_ui_testing/tom_ui_testing.dart';

import 'support/stub_application.dart';

void main() {
  setUpAll(() async {
    await loadTomGoldenFonts();
    useTomTestlogComparator('test/area_layout_golden_test.dart');
  });

  tomGoldenTestWidgets(
    'the Notes area with two panes and the bottom panel',
    'area_layout_notes',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stub = StubApplication(notesBadge: ValueNotifier(2));
      addTearDown(stub.dispose);
      final layout = stub.controller;
      await layout.restore();
      await layout.openEditorFor(Uri.parse('file:///notes/plan.md'));
      layout.splitRight(
        editor: StubEditor(Uri.parse('file:///notes/ideas.md')),
      );
      layout
        ..selectLeftTab('outline')
        ..selectBottomTab('problems');
      await tester.pumpWidget(stub.app());
      await tester.pumpAndSettle();

      await expectTomShot(
        tester,
        shot: find.byType(TomAreaLayout),
        content: find.byType(TomAreaLayout),
        marker: 'ideas.md',
        reason: 'the second pane shows its editor tab',
        path: 'goldens/area_layout_notes.png',
      );
    },
  );

  tomGoldenTestWidgets(
    'the Board area with configuration in the left panel, dark',
    'area_layout_board_configuration_dark',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stub = StubApplication();
      addTearDown(stub.dispose);
      final layout = stub.controller;
      await layout.restore();
      layout
        ..selectArea('board')
        ..showPinned(TomPinnedAreaKind.configuration);
      await tester.pumpWidget(stub.app(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      await expectTomShot(
        tester,
        shot: find.byType(TomAreaLayout),
        content: find.byType(TomAreaLayout),
        marker: 'Settings tiles',
        reason: 'configuration shows in the left panel',
        path: 'goldens/area_layout_board_configuration_dark.png',
      );
    },
  );
}
