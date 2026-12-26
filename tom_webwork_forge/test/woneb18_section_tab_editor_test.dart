/// 06_woneb18 — Forge's section tab is drawn by the same tab editor the
/// standalone shell and Webforge's Webwork application use (D37 §2.3).
///
/// - T1: a section opened in a Forge panel application draws through a
///   `WebworkTabEditor` (its graded section body), and the tabs know its tab
///   as a hosted one while it is open;
/// - T2: a view mode chosen through the tab's own control is the editor's,
///   and the tab's place (view mode, block, scroll) round-trips through the
///   editor's view state;
/// - T3: the section editor's grade holds the document read-only while the
///   Forge tab shows it, also after the session's own tabs change, and lets
///   go when the tab closes;
/// - T4: a Save as moves the tab to the copy with its place.
@Timeout(Duration(minutes: 5))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart' show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'support/wonecmpc31_hosting.dart';

void main() {
  testWidgets('T1: the Forge section tab draws through the tab editor, and '
      'its tab is hosted while it is open [1226]', (tester) async {
    final hosted = Wonecmpc31Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    final editor = (await tester.runAsync(
      () => hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text),
    ))!;
    await tester.pumpAndSettle();

    expect(editor.tabEditor, isA<WebworkTabEditor>());
    expect(identical(editor.tabEditor.tab, editor.tab), isTrue);
    expect(editor.tab.sectionId, wonecmpc31Text);
    expect(editor.uri.toString(), '$wonecmpc31Locator#$wonecmpc31Text');
    // The tab editor's body: the graded section editor, as standalone.
    expect(find.byType(WebworkGradedSectionEditor), findsOneWidget);
    expect(
      find.text('Ships come in at dawn.', findRichText: true),
      findsWidgets,
    );
    expect(hosted.app.tabs.hostedTabs, contains(editor.tab));
    // Not one of the area layout's tabs.
    expect(hosted.app.tabs.sectionTabs, isNot(contains(editor.tab)));

    hosted.shell.layout.closeEditor(editor);
    await tester.pumpAndSettle();
    expect(hosted.module.openSectionEditors, isEmpty);
    expect(hosted.app.tabs.hostedTabs, isEmpty);

    await hosted.close(tester);
  });

  testWidgets('T2: the view mode is the tab\'s, and the place round-trips '
      '[1226]', (tester) async {
    final hosted = Wonecmpc31Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    final editor = (await tester.runAsync(
      () => hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text),
    ))!;
    await tester.pumpAndSettle();

    // Chosen as the frame's own control chooses it.
    hosted.app.tabs.setViewMode(editor.tab, WebworkViewMode.source);
    await tester.pumpAndSettle();
    expect(editor.viewMode, WebworkViewMode.source);

    editor.tab
      ..selection = 'block-7'
      ..scroll = 240;
    final state = editor.saveState()!;
    expect(state['viewMode'], 'source');
    expect(state['block'], 'block-7');
    expect(state['scroll'], 240);

    final again = (await tester.runAsync(
      () => hosted.module.openSection(wonecmpc31Locator, wonecmpc31Notes),
    ))!;
    again.restoreState(state);
    expect(again.viewMode, WebworkViewMode.source);
    expect(again.tab.selection, 'block-7');
    expect(again.tab.scroll, 240);
    expect(hosted.app.blockSelection?.blockId, 'block-7');

    await hosted.close(tester);
  });

  testWidgets('T3: the section editor\'s grade holds the document read-only '
      'while the Forge tab shows it [1226]', (tester) async {
    await withAuthGrades(
      {'tom_webwork_ui.editors.richtextEditor': TomAuthState.read},
      () async {
        final hosted = Wonecmpc31Hosted.create(tester);
        await tester.pumpWidget(hosted.widget());
        final editor = (await tester.runAsync(
          () => hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text),
        ))!;
        await tester.pumpAndSettle();
        expect(hosted.app.isReadOnly(wonecmpc31Locator), isTrue);

        // The session's own tabs change: the hosted tab's hold stays.
        hosted.app.tabs.openSection(
          locator: wonecmpc31Locator,
          sectionId: wonecmpc31Root,
        );
        await tester.pumpAndSettle();
        hosted.app.tabs.remove(hosted.app.tabs.activeTab!);
        // At once, not only once the Forge tab is drawn again: the hold is
        // never dropped in between.
        expect(hosted.app.isReadOnly(wonecmpc31Locator), isTrue);
        await tester.pumpAndSettle();
        expect(hosted.app.isReadOnly(wonecmpc31Locator), isTrue);

        hosted.shell.layout.closeEditor(editor);
        await tester.pumpAndSettle();
        expect(hosted.app.isReadOnly(wonecmpc31Locator), isFalse);

        await hosted.close(tester);
      },
    );
  });

  testWidgets('T4: a Save as moves the tab to the copy with its place '
      '[1226]', (tester) async {
    final hosted = Wonecmpc31Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    final editor = (await tester.runAsync(
      () => hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text),
    ))!;
    await tester.pumpAndSettle();
    hosted.app.tabs.setViewMode(editor.tab, WebworkViewMode.split);
    editor.tab.selection = 'block-3';
    await tester.pumpAndSettle();

    hosted.app.relocateDocument(
      wonecmpc31Locator,
      WebworkOpenDocument(
        locator: wonecmpc31Moved,
        document: hosted.app.workspace.documentAt(wonecmpc31Locator)!,
      ),
    );
    await tester.pumpAndSettle();

    final moved =
        hosted.module.openSectionEditors[(wonecmpc31Moved, wonecmpc31Text)]!;
    expect(moved.viewMode, WebworkViewMode.split);
    expect(moved.tab.selection, 'block-3');
    expect(hosted.app.tabs.hostedTabs, [moved.tab]);

    await hosted.close(tester);
  });
}
