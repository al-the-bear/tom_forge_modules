/// 06_woneb13: the Documents area's tabs are kit editors in the area
/// layout's panes (D4 §2.2, §2.7).
///
/// What these pin:
///
/// - a tab's URI names what it shows, and reads back (T1);
/// - opening a section reveals its tab in the target pane instead of adding
///   a second, splits on request, and refuses a fifth pane (T2);
/// - the workspace's documents drive the tabs: opening one shows its root,
///   closing one drops its tabs, Save as moves them with the model (T3);
/// - a tab's view mode is kept with the layout, and the open documents and
///   the tabs come back after a restart (T4);
/// - a remembered tab whose document is not reopened comes back as a
///   placeholder without a prompt, and becomes its tab once the document
///   opens (T5);
/// - the editing area's entries a device stored before are read into the
///   area layout's form (T6);
/// - the layout's close question goes through the shell's guard, and a
///   placeholder closes unasked (T7);
/// - the placeholder's Locate and Close are graded (T8);
/// - a tab's title and dirty mark follow its document (T9).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeMemoryStateStore;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const r0 = '13b00000-0000-4000-9000-0000000000a0';
const r1 = '13b00000-0000-4000-9000-0000000000a1';
const r2 = '13b00000-0000-4000-9000-0000000000a2';
const locA = 'mem:/w/a/handbook.webwork';
const locB = 'mem:/w/a/copy.webwork';
const locGone = 'mem:/w/a/gone.webwork';

WebworkDocument handbook() => WebworkDocument.of(
  rootId: r0,
  sections: [
    WebworkSection(
      id: r0,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: r1)),
        WebworkChild(ref: WebworkRef(sectionId: r2)),
      ],
    ),
    WebworkSection(id: r1, headline: 'Intro', type: WebworkBodyKind.richtext),
    WebworkSection(id: r2, headline: 'Guide', type: WebworkBodyKind.richtext),
  ],
);

/// An app over one in-memory remote, as a root wires it.
WebworkAppState newApp([TomMemoryRemote? remote]) {
  final provider = TomKdbxKeyProvider();
  final keys = WebworkKeyController(
    provider: provider,
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(remote ?? TomMemoryRemote())],
      codecs: const [WebworkBundleDocumentCodec()],
    ),
    keys: keys,
  );
}

void main() {
  group('tabs', () {
    test('T1: a tab\'s URI names what it shows and reads back', () {
      final tabs = <WebworkPaneTab>[
        WebworkTab(documentLocator: locA, sectionId: r1),
        WebworkFileTab(root: '/r', path: 'a/b.md'),
        WebworkViewTab(viewId: 'quest', root: '/r', path: 'q'),
      ];
      for (final tab in tabs) {
        final back = webworkTabOf(webworkTabUri(tab));
        expect(back.runtimeType, tab.runtimeType);
        expect(webworkTabUri(back!), webworkTabUri(tab));
      }
      expect(webworkTabOf(Uri.parse('file:///x')), isNull);
      expect(webworkTabOf(Uri.parse('webwork:/section?document=x')), isNull);
    });

    test('T2: opening reveals in the target pane, splits on request, and '
        'refuses a fifth pane', () async {
      final app = newApp();
      addTearDown(app.dispose);
      await app.areaLayout.restore();
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locA, document: handbook()),
      );
      final tabs = app.tabs;
      expect(tabs.panes.single.tabs.single, isA<WebworkTab>());

      final intro = tabs.openSection(locator: locA, sectionId: r1);
      expect(tabs.openSection(locator: locA, sectionId: r1), same(intro));
      expect(tabs.panes.single.tabs, hasLength(2));
      expect(tabs.activeTab, same(intro));

      final split = tabs.openSection(locator: locA, sectionId: r1, split: true);
      expect(split, isNot(same(intro)));
      expect(tabs.panes, hasLength(2));
      expect(tabs.activePaneIndex, 1);
      expect(tabs.editorOf(intro)!.title.value, 'Intro');

      tabs.openSection(locator: locA, sectionId: r2, newPaneAt: 0);
      expect(tabs.panes, hasLength(3));
      expect(tabs.activePaneIndex, 0);
      expect(tabs.splitRight(), 1);
      expect(tabs.splitRight(), -1);
      expect(tabs.panes, hasLength(4));
    });

    test('T3: the workspace\'s documents drive the tabs', () async {
      final app = newApp();
      addTearDown(app.dispose);
      await app.areaLayout.restore();
      final document = handbook();
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locA, document: document),
      );
      final intro = app.tabs.openSection(locator: locA, sectionId: r1);

      // Save as: same model, new locator — the tabs follow.
      app.relocateDocument(
        locA,
        WebworkOpenDocument(locator: locB, document: document),
      );
      expect(intro.documentLocator, locB);
      expect(app.tabs.isOpen(intro), isTrue);
      expect(app.tabs.latestTabFor(locB), isNotNull);

      app.workspace.closeDocument(locB);
      expect(app.tabs.sectionTabs, isEmpty);
      expect(app.tabs.panes.single.tabs, isEmpty);

      // Registered without a reveal (a restore): no tab.
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locA, document: handbook()),
        reveal: false,
      );
      expect(app.tabs.sectionTabs, isEmpty);
    });

    test('T4: the view mode, the open documents and the tabs come back after '
        'a restart', () async {
      final remote = TomMemoryRemote();
      final store = ForgeMemoryStateStore();
      final first = newApp(remote);
      await first.lifecycle.save(
        WebworkOpenDocument(locator: locA, document: handbook()),
      );
      await restoreWebworkWorkspace(first, store: store);
      first.workspace.openDocument(await first.lifecycle.open(locA));
      final intro = first.tabs.openSection(locator: locA, sectionId: r1);
      first.tabs.setViewMode(intro, WebworkViewMode.source);
      await first.areaLayout.flushed();
      first.dispose();

      final second = newApp(remote);
      addTearDown(second.dispose);
      await restoreWebworkWorkspace(second, store: store);
      expect(second.workspace.documents.keys, [locA]);
      final back = second.tabs.panes.single.tabs;
      expect(back, hasLength(2));
      final restored = back.whereType<WebworkTab>().last;
      expect(restored.sectionId, r1);
      expect(restored.viewMode, WebworkViewMode.source);
      expect(second.tabs.activeTab?.sectionId, r1);
    });

    test('T5: a tab whose document was not reopened is a placeholder until '
        'the document opens', () async {
      final store = ForgeMemoryStateStore(
        initial: {
          'workspaceLayout': webworkMigrateEditingArea({
            'documents': [locGone],
            'panes': [
              {
                'weight': 1,
                'active': 0,
                'tabs': [
                  {'document': locGone, 'section': r1, 'view': 'rendered'},
                ],
              },
            ],
          }),
        },
      );
      final app = newApp();
      addTearDown(app.dispose);
      await restoreWebworkWorkspace(app, store: store);
      final editor = app.tabs.activeEditor;
      expect(editor, isA<WebworkPlaceholderEditor>());
      expect(app.tabs.notReopened, contains(locGone));
      expect(app.workspace.documents, isEmpty);

      final document = handbook();
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locGone, document: document),
        reveal: false,
      );
      expect(app.tabs.activeEditor, isA<WebworkTabEditor>());
      expect(app.tabs.activeTab?.sectionId, r1);
      expect(app.tabs.notReopened, isEmpty);
    });

    test('T6: a device\'s old editing-area entries read into the area '
        'layout\'s form', () {
      final migrated = webworkMigrateEditingArea({
        'area': 'documents',
        'areas': {
          'documents': {
            'left': {'width': 300},
          },
        },
        'documents': [locA],
        'activePane': 0,
        'panes': [
          {
            'weight': 0.5,
            'active': 1,
            'tabs': [
              {'document': locA, 'section': r1, 'view': 'split'},
              {'settings': true},
              {'broken': 1},
            ],
          },
        ],
      });
      expect(migrated.keys, isNot(contains('documents')));
      final area = (migrated['areas'] as Map)['documents'] as Map;
      expect(area['left'], {'width': 300});
      expect(area['state'], {
        'documents': [locA],
      });
      final pane = (area['panes'] as List).single as Map;
      expect(pane['active'], 1);
      expect(pane['editors'], [
        {
          'uri': webworkTabUri(WebworkTab(documentLocator: locA, sectionId: r1))
              .toString(),
          'state': {'view': 'split'},
        },
        // The settings page of an earlier build is the Configuration area
        // now (D4 §5): its tab is not brought back.
      ]);
      // A mapping already in the new form is left alone.
      expect(webworkMigrateEditingArea(migrated), same(migrated));
    });

    test('T7: the close question goes through the guard; a placeholder '
        'closes unasked', () async {
      final app = newApp();
      addTearDown(app.dispose);
      await app.areaLayout.restore();
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locA, document: handbook()),
      );
      final asked = <WebworkPaneTab>[];
      app.tabs.closeGuard = (tab) async {
        asked.add(tab);
        return false;
      };
      final root = app.tabs.activeTab!;
      expect(await app.tabs.close(root), isFalse);
      expect(asked, [root]);
      expect(app.tabs.isOpen(root), isTrue);

      final placeholder = WebworkPlaceholderEditor(
        uri: Uri.parse('webwork:/settings'),
        reason: 'gone',
        headline: 'x',
      );
      expect(await app.tabs.confirmClose(placeholder), isTrue);

      app.tabs.remove(root);
      expect(app.tabs.isOpen(root), isFalse);
    });
  });

  group('titles', () {
    test('T9: a tab\'s title and dirty mark follow its document', () async {
      final app = newApp();
      addTearDown(app.dispose);
      await app.areaLayout.restore();
      final open = WebworkOpenDocument(locator: locA, document: handbook());
      app.workspace.openDocument(open);
      final intro = app.tabs.openSection(locator: locA, sectionId: r1);
      final editor = app.tabs.editorOf(intro)!;
      expect(editor.title.value, 'Intro');
      expect(editor.isDirty.value, isFalse);

      open.document.updateHeadline(r1, 'Welcome');
      await Future<void>.delayed(Duration.zero);
      expect(editor.title.value, 'Welcome');
      expect(editor.isDirty.value, isTrue);

      open.document.markClean();
      app.workspace.documentSaved(locA);
      expect(editor.isDirty.value, isFalse);
    });
  });

  group('placeholder', () {
    Widget host(WebworkAppState app, WebworkPlaceholderEditor editor) =>
        WebworkAppScope(
          state: app,
          child: MaterialApp(
            home: Scaffold(body: Builder(builder: editor.buildMain)),
          ),
        );

    testWidgets('T8: Locate and Close are graded', (tester) async {
      final app = newApp();
      addTearDown(app.dispose);
      final editor = WebworkPlaceholderEditor(
        uri: Uri.parse('webwork:/section?document=$locGone&section=$r1'),
        reason: 'It needs its key.',
        headline: 'gone.webwork',
      );
      await tester.pumpWidget(host(app, editor));
      expect(find.text('"gone.webwork" was not reopened.'), findsOneWidget);
      expect(
        find.byKey(const Key('webwork-placeholder-close')),
        findsOneWidget,
      );

      TomAuthorization.adapter = GradesAuthorizationAdapter({
        'tom_webwork_ui.tabs.closeButton': TomAuthState.none,
      });
      addTearDown(TomAuthorization.reset);
      await tester.pumpWidget(host(app, editor));
      await tester.pump();
      expect(find.byKey(const Key('webwork-placeholder-close')), findsNothing);
    });
  });
}
