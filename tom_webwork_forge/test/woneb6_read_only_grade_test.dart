/// webwork 05d_woneb6 — the `read` grade in Forge (the workspace guideline
/// `ui_authorization.md` section 3; Forge's page, "Read-only editors").
///
/// Forge sets `ForgeEditor.authorizationReadOnly` while the user may only
/// read an editor. `ForgeWebworkEditor` passes it to the session state, and
/// Webwork's own read-only switch does the rest: the section's body is drawn
/// without editing, the frame offers no change, and every action that
/// changes the document is unavailable. Navigating, searching, selecting and
/// copying go on, and editing comes back when the value is false again.
///
/// The rich-text body is the production one (`registerWebworkContentViews`),
/// typed into through the editor package's own transactions, as the
/// document editor's suites type.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart' show forgeEditorRefuses;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_rich_text_editor/appflowy.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_webwork_views/tom_webwork_views.dart';

const _locator = 'mem:/vault/graded.webwork.zip';
const _idRoot = 'b6000000-0000-4000-8000-000000000001';
const _idText = 'b6000000-0000-4000-8000-000000000002';

WebworkDocument _doc() => WebworkDocument.of(
  rootId: _idRoot,
  sections: [
    WebworkSection(
      id: _idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: _idText))],
    ),
    WebworkSection(
      id: _idText,
      headline: 'Notes',
      type: WebworkBodyKind.richtext,
      categories: const ['draft'],
      content: const {
        'blocks': [
          {
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': 'Hello world'},
              ],
            },
          },
        ],
      },
    ),
  ],
);

({WebworkAppState app, ForgeWebworkEditor editor}) _hosted() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
  registerWebworkContentViews(app);
  app.workspace.openDocument(
    WebworkOpenDocument(locator: _locator, document: _doc()),
  );
  app.workspace.openSection(locator: _locator, sectionId: _idText);
  return (
    app: app,
    editor: ForgeWebworkEditor(app: app, documentLocator: _locator),
  );
}

Future<void> _show(WidgetTester tester, ForgeWebworkEditor editor) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: editor.buildMain)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Records what reaches the platform clipboard.
List<String> _captureClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      if (call.method == 'Clipboard.getData') return {'text': ''};
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

AppFlowyEditor _body(WidgetTester tester) =>
    tester.widget<AppFlowyEditor>(find.byType(AppFlowyEditor));

/// Types [text] at the end of the first paragraph, as the editor package
/// types: one transaction on the body's editor state.
Future<void> _type(WidgetTester tester, String text) async {
  final state = _body(tester).editorState;
  final node = state.document.root.children.first;
  final offset = node.delta?.length ?? 0;
  await state.apply(state.transaction..insertText(node, offset, text));
  await tester.pumpAndSettle();
}

String _stored(WebworkAppState app) {
  final blocks =
      app.workspace.documents[_locator]!.sections[_idText]!.content['blocks']
          as List;
  final data = (blocks.first as Map)['data'] as Map;
  return ((data['delta'] as List).first as Map)['insert'] as String;
}

/// The changing actions offered at the section, judged at it.
List<WebworkAction> _changingActionsAt(WebworkActionFocus focus) => [
  for (final action in webworkActions)
    if (action.changesDocument && action.appliesTo(focus)) action,
];

void main() {
  group('WONEB6 ForgeWebworkEditor takes no edit while authorizationReadOnly '
      'is set', () {
    testWidgets('WONEB6-1: read-only, typing and the structure actions leave '
        'the document as it is', (tester) async {
      final h = _hosted();
      addTearDown(h.editor.dispose);
      await _show(tester, h.editor);

      h.editor.authorizationReadOnly.value = true;
      await tester.pumpAndSettle();

      // The grade reaches the session state and the editor's signal.
      expect(h.app.isReadOnly(_locator), isTrue);
      expect(h.editor.capabilities.isReadOnly, isTrue);
      expect(h.editor.stateSnapshot.isEditable, isFalse);

      // Typing: the body is drawn without editing, and an edit made in its
      // editor state is not written to the section.
      expect(_body(tester).editable, isFalse);
      final revision = h.app.workspace.isDirty(_locator);
      await _type(tester, ' and more');
      expect(_stored(h.app), 'Hello world');
      expect(h.app.workspace.isDirty(_locator), revision);

      // The standard actions that change or save the document are refused.
      for (final id in const [
        StandardEditingActions.undoActionId,
        StandardEditingActions.redoActionId,
        StandardEditingActions.saveActionId,
        StandardEditingActions.cutActionId,
        StandardEditingActions.pasteActionId,
      ]) {
        expect(h.editor.isActionEnabled(id), isFalse, reason: id);
        expect(h.editor.executeAction(id), isFalse, reason: id);
      }

      // The structure actions and every other changing action: listed as the
      // editor's own editing actions, so Forge refuses them and shows them
      // not permitted, and unavailable in Webwork's own table with the read
      // grade's reason.
      final focus = WebworkActionFocus.at(
        h.app,
        const WebworkSectionTarget(_locator, _idText),
      );
      final changing = _changingActionsAt(focus);
      expect(
        changing.map((a) => a.id),
        containsAll([
          webworkExtractId,
          webworkInlineId,
          webworkInsertReferenceId,
          webworkNewSectionId,
        ]),
      );
      for (final action in changing) {
        expect(
          h.editor.ownEditingActionIds,
          contains(action.id),
          reason: action.id,
        );
        expect(forgeEditorRefuses(h.editor, action.id), isTrue);
        expect(action.offeredAt(h.app, focus), isFalse, reason: action.id);
        expect(
          action.unavailable(h.app, focus),
          webworkReadOnlyReason(),
          reason: action.id,
        );
      }
      // The Explorer's fold changes the view, not the document.
      expect(
        h.editor.ownEditingActionIds,
        isNot(contains(webworkToggleFoldId)),
      );

      // The frame offers no category change, and the source is not applied.
      expect(find.byKey(const Key('webwork-frame-category-add')), findsNothing);
      expect(
        find.byKey(const Key('webwork-frame-category-remove-draft')),
        findsNothing,
      );
      final document = h.app.workspace.documents[_locator]!;
      expect(document.sections.length, 2);
      expect(document.sections[_idText]!.categories, ['draft']);
    });

    testWidgets('WONEB6-2: read-only, searching, selecting and copying go '
        'on', (tester) async {
      final h = _hosted();
      addTearDown(h.editor.dispose);
      final copied = _captureClipboard(tester);
      await _show(tester, h.editor);
      h.editor.authorizationReadOnly.value = true;
      await tester.pumpAndSettle();

      // Searching the open set.
      final hits = h.app.search.query(const WebworkSearchQuery(text: 'Hello'));
      expect(hits.map((e) => e.sectionId), contains(_idText));

      // Selecting and copying the body through Forge's reading actions.
      await tester.tap(
        find.textContaining('Hello world', findRichText: true).first,
      );
      await tester.pumpAndSettle();
      for (final id in const [
        StandardEditingActions.copyActionId,
        StandardEditingActions.selectAllActionId,
      ]) {
        expect(h.editor.supportedActionIds, contains(id));
        expect(forgeEditorRefuses(h.editor, id), isFalse, reason: id);
      }
      expect(
        h.editor.executeAction(StandardEditingActions.selectAllActionId),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(
        h.editor.executeAction(StandardEditingActions.copyActionId),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(copied.join(), contains('Hello world'));
      expect(_stored(h.app), 'Hello world');
    });

    testWidgets('WONEB6-3: editing works again once the value is false', (
      tester,
    ) async {
      final h = _hosted();
      addTearDown(h.editor.dispose);
      await _show(tester, h.editor);
      h.editor.authorizationReadOnly.value = true;
      await tester.pumpAndSettle();
      await _type(tester, ' refused');
      expect(_stored(h.app), 'Hello world');

      h.editor.authorizationReadOnly.value = false;
      await tester.pumpAndSettle();

      expect(h.app.isReadOnly(_locator), isFalse);
      expect(h.editor.capabilities.isReadOnly, isFalse);
      expect(_body(tester).editable, isTrue);
      await _type(tester, ' again');
      expect(_stored(h.app), 'Hello world again');
      expect(
        h.editor.isActionEnabled(StandardEditingActions.undoActionId),
        isTrue,
      );
      final focus = WebworkActionFocus.at(
        h.app,
        const WebworkSectionTarget(_locator, _idText),
      );
      expect(
        webworkActions
            .firstWhere((a) => a.id == webworkNewSectionId)
            .unavailable(h.app, focus),
        isNot(webworkReadOnlyReason()),
      );
      expect(
        find.byKey(const Key('webwork-frame-category-add')),
        findsOneWidget,
      );
    });

    testWidgets('WONEB6-4: the document stays read-only while any editor '
        'showing it is graded read', (tester) async {
      final h = _hosted();
      final section = ForgeWebworkSectionEditor(
        app: h.app,
        documentLocator: _locator,
        sectionId: _idText,
      );
      h.editor.authorizationReadOnly.value = true;
      section.authorizationReadOnly.value = true;
      h.editor.authorizationReadOnly.value = false;
      expect(h.app.isReadOnly(_locator), isTrue);
      expect(h.editor.capabilities.isReadOnly, isTrue);
      section.dispose();
      expect(h.app.isReadOnly(_locator), isFalse);
      h.editor.dispose();
    });
  });
}
