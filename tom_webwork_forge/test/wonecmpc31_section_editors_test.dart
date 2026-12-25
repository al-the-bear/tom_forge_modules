/// wonecmpc31 — D37 §2.3: Webwork's editors and views as generic Forge
/// editors and views, in any Forge application's panels.
///
/// A section opens as a Forge tab of its own (`ForgeWebworkSectionEditor`,
/// URI `<locator>#<sectionId>`) beside its document's tab, sharing the
/// document's one history: undo, redo, dirty and save act on the document.
/// The module contributes the Categories and AI Trail views beside the
/// others, the status line's background indicators as status-bar items and
/// the formatting group as Forge actions. Its golden is in
/// `goldens/wonecmpc31_section_editors_goldens_test.dart`.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_test_support/roots.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'support/wonecmpc31_hosting.dart';

/// A rich-text body that records what it was told.
class _Sink extends ChangeNotifier implements TomRichTextCommandSink {
  final List<TomRichTextCommand> applied = [];

  @override
  TomRichTextState get state => TomRichTextState.none;

  @override
  bool supports(TomRichTextCommand command) => command is TomToggleMark;

  @override
  Future<void> apply(TomRichTextCommand command) async => applied.add(command);
}

void main() {
  testWidgets(
    'WONECMPC31-1: a section opens as a Forge tab of its own — its URI, '
    'title and body — and the open-in-tab action opens the focused one '
    '[1104]',
    (tester) async {
      final hosted = Wonecmpc31Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      await tester.pumpAndSettle();

      final editor = (await hosted.module.openSection(
        wonecmpc31Locator,
        wonecmpc31Text,
      ))!;
      await tester.pumpAndSettle();
      expect(editor.uri.toString(), '$wonecmpc31Locator#$wonecmpc31Text');
      expect(editor.title.value, 'Arrivals');
      expect(editor.titleExtension.value, 'harbour.webwork.zip');
      expect(hosted.module.openSectionEditors.keys, [
        (wonecmpc31Locator, wonecmpc31Text),
      ]);
      expect(hosted.shell.systemState.openEditors, contains(editor));
      expect(hosted.shell.systemState.activeEditor, same(editor));
      expect(
        find.text('Ships come in at dawn.', findRichText: true),
        findsWidgets,
      );
      // Opening it again activates the same tab.
      expect(
        await hosted.module.openSection(wonecmpc31Locator, wonecmpc31Text),
        same(editor),
      );
      expect(
        await hosted.module.openSection(wonecmpc31Locator, 'no-such'),
        isNull,
      );

      // From the document's tab, the focused section opens in its own.
      final document = hosted.module.openEditors[wonecmpc31Locator]!;
      hosted.app.workspace.openSection(
        locator: wonecmpc31Locator,
        sectionId: wonecmpc31Notes,
      );
      (hosted.shell.layout as DefaultLayoutController).openEditor(
        document,
        document.uri,
      );
      await tester.pumpAndSettle();
      expect(hosted.module.openSectionTabAction.isEnabled(), isTrue);
      await hosted.module.openSectionTabAction.execute(const {});
      await tester.pumpAndSettle();
      expect(
        hosted.module.openSectionEditors.keys,
        containsAll([
          (wonecmpc31Locator, wonecmpc31Text),
          (wonecmpc31Locator, wonecmpc31Notes),
        ]),
      );

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC31-2: the section tab shares the document\'s history — undo, '
    'redo and dirty act on the document, and nothing is handed to Forge '
    '[1104]',
    (tester) async {
      final hosted = Wonecmpc31Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      await tester.pumpAndSettle();
      final section = (await hosted.module.openSection(
        wonecmpc31Locator,
        wonecmpc31Text,
      ))!;
      final document = hosted.module.openEditors[wonecmpc31Locator]!;
      await tester.pumpAndSettle();
      expect(identical(section.undoStack, document.undoStack), isTrue);

      final model = hosted.app.workspace.documentAt(wonecmpc31Locator)!;
      model.markClean();
      hosted.app.workspace.documentSaved(wonecmpc31Locator);
      model.updateHeadline(wonecmpc31Text, 'Arrivals and departures');
      await tester.pumpAndSettle();
      expect(section.title.value, 'Arrivals and departures');
      expect(section.isDirty.value, isTrue);
      expect(document.isDirty.value, isTrue);

      expect(
        section.supportedActionIds,
        containsAll([
          StandardEditingActions.undoActionId,
          StandardEditingActions.redoActionId,
          StandardEditingActions.saveActionId,
        ]),
      );
      expect(
        section.executeAction(StandardEditingActions.undoActionId),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(model.sections[wonecmpc31Text]!.headline, 'Arrivals');
      expect(section.isDirty.value, isFalse, reason: 'back at the save');
      expect(document.isDirty.value, isFalse);
      expect(
        section.executeAction(StandardEditingActions.redoActionId),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(document.isDirty.value, isTrue);

      expect(section.getUndoHistoryMetadata(), isNull, reason: 'D2 §7');
      expect(section.getContent(), isNull);

      // The view state: the view mode and the selected block, ids only.
      section.viewMode = WebworkViewMode.source;
      hosted.app.setBlockSelection(
        const WebworkBlockSelection(
          documentLocator: wonecmpc31Locator,
          sectionId: wonecmpc31Text,
          blockId: 'b1',
        ),
      );
      final state = section.saveState()!;
      expect(state['viewMode'], 'source');
      expect(state['block'], 'b1');
      section.viewMode = WebworkViewMode.rendered;
      hosted.app.setBlockSelection(null);
      section.restoreState(state);
      expect(section.viewMode, WebworkViewMode.source);
      expect(hosted.app.blockSelection?.blockId, 'b1');

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC31-3: closing the section tab leaves the document; a Save as '
    'moves the section tab with its view mode; closing the document closes '
    'it [1104]',
    (tester) async {
      final hosted = Wonecmpc31Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      await tester.pumpAndSettle();
      final layout = hosted.shell.layout as DefaultLayoutController;

      final first = (await hosted.module.openSection(
        wonecmpc31Locator,
        wonecmpc31Text,
      ))!;
      await tester.pumpAndSettle();
      layout.closeEditor(first);
      await tester.pumpAndSettle();
      expect(hosted.module.openSectionEditors, isEmpty);
      expect(hosted.app.workspace.documents.keys, [wonecmpc31Locator]);

      final section = (await hosted.module.openSection(
        wonecmpc31Locator,
        wonecmpc31Text,
      ))!;
      section.viewMode = WebworkViewMode.split;
      await tester.pumpAndSettle();
      hosted.app.relocateDocument(
        wonecmpc31Locator,
        WebworkOpenDocument(
          locator: wonecmpc31Moved,
          document: hosted.app.workspace.documentAt(wonecmpc31Locator)!,
        ),
      );
      await tester.pumpAndSettle();
      expect(hosted.module.openSectionEditors.keys, [
        (wonecmpc31Moved, wonecmpc31Text),
      ]);
      final moved =
          hosted.module.openSectionEditors[(wonecmpc31Moved, wonecmpc31Text)]!;
      expect(moved.viewMode, WebworkViewMode.split);
      expect(hosted.shell.systemState.openEditors, isNot(contains(section)));

      hosted.app.workspace.closeDocument(wonecmpc31Moved);
      await tester.pumpAndSettle();
      expect(hosted.module.openSectionEditors, isEmpty);
      expect(hosted.shell.systemState.openEditors, isNot(contains(moved)));

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC31-4: the views include Categories and the AI trail, the '
    'status line\'s indicators are status-bar items, and the formatting '
    'group is Forge actions sent to the focused body [1104]',
    (tester) async {
      final hosted = Wonecmpc31Hosted.create(tester);
      final titles = hosted.module.views.map((v) => v.title.value).toList();
      expect(titles, [
        'Webwork Explorer',
        'Webwork Search',
        'Webwork Outline',
        'Webwork Categories',
        'Webwork Boards',
        'Webwork AI Trail',
        'Webwork Collaboration',
      ]);
      for (final title in ['Webwork Categories', 'Webwork AI Trail']) {
        final view = hosted.module.views.firstWhere(
          (v) => v.title.value == title,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: Builder(builder: view.buildMain)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: title);
      }
      expect(
        find.byType(WebworkCategoriesPanel),
        findsNothing,
        reason: 'the last view drawn is the trail',
      );

      // The status line's indicators: an item each, shown while it has
      // something to say. With no AI transport configured AI is silent, as
      // the standalone status line is (D13 §8), and nothing is unsynced yet.
      expect(hosted.module.statusBarItems, hasLength(4));
      for (final item in hosted.module.statusBarItems.skip(1)) {
        expect(
          item.isActive(hosted.shell.systemState),
          item.text.value.isNotEmpty,
        );
      }
      expect(hosted.module.statusBarItems[3].text.value, isEmpty);

      // Formatting, through the focused body.
      expect(hosted.module.formattingActions.map((a) => a.id).toList(), [
        for (final f in webworkFormattingActions) f.id,
      ]);
      await tester.pumpWidget(hosted.widget());
      await tester.pumpAndSettle();
      await hosted.module.openSection(wonecmpc31Locator, wonecmpc31Notes);
      await tester.pumpAndSettle();
      final sink = _Sink();
      hosted.app.richText.register(
        sink,
        locator: wonecmpc31Locator,
        sectionId: wonecmpc31Notes,
      );
      ForgeAction format(String id) =>
          hosted.module.formattingActions.firstWhere((a) => a.id == id);
      expect(format('webwork.format.bold').isEnabled(), isTrue);
      expect(
        format('webwork.format.divider').isEnabled(),
        isFalse,
        reason: 'a body that cannot take it',
      );
      await format('webwork.format.bold').execute(const {});
      expect(sink.applied, hasLength(1));
      expect((sink.applied.single as TomToggleMark).mark, TomRichTextMark.bold);
      hosted.app.richText.withdraw(sink);
      expect(format('webwork.format.bold').isEnabled(), isFalse);

      await hosted.close(tester);
    },
  );

  test(
    'WONECMPC31-5: a `<locator>#<sectionId>` URI Forge hands the module opens '
    'that section as its own tab — how a section tab comes back [1104]',
    () async {
      final dir = tomWorkspaceZtmp().createTempSync('wonecmpc31-uri-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final bundle = '${dir.path}/harbour.webwork';
      final writer = webworkForgeDefaultApp(WebworkForgeHosting.fresh());
      await writer.lifecycle.save(
        WebworkOpenDocument(locator: bundle, document: wonecmpc31Doc()),
      );
      writer.dispose();

      final shell = DefaultShellApi.withDefaults(
        fileSystemSeed: const {},
        appName: 'wonecmpc31-uri',
        navigatorKey: GlobalKey<NavigatorState>(),
      );
      final module = WebworkForgeModule();
      module.activate(shell);
      addTearDown(module.deactivate);
      expect(
        module.openUri(Uri.directory(bundle).replace(fragment: wonecmpc31Text)),
        isTrue,
      );
      for (var i = 0; i < 40 && module.openSectionEditors.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      final key = module.openSectionEditors.keys.single;
      expect(key.$2, wonecmpc31Text);
      expect(module.openEditors.keys, [
        key.$1,
      ], reason: 'its document is open in the session, with its own tab');
      expect(Directory(bundle).existsSync(), isTrue);
    },
  );
}
