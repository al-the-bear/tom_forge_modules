/// wonetesta10 — the shell's half of D36: file kinds by name (§5.1), and file
/// and view tabs beside section tabs (§5.4) — opened, persisted and restored.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeMemoryStateStore;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A host that draws its area and its file tabs as labels.
class _StubHost implements WebworkWorkspaceHost {
  @override
  Widget buildArea(BuildContext context) => const Text('stub area');

  @override
  Widget buildFileTab(BuildContext context, WebworkFileTab tab) =>
      Text('stub file ${tab.path}');

  @override
  Future<bool> exists(String root, String path) async => true;

  @override
  bool isDirty(WebworkFileTab tab) => false;

  @override
  Future<bool> mayClose(BuildContext context, WebworkFileTab tab) async => true;

  @override
  Listenable get changes => const _Never();

  @override
  List<WebworkFileTab> get dirtyFiles => const [];

  @override
  Future<bool> save(BuildContext context, WebworkFileTab tab) async => true;

  @override
  Future<bool> settle(BuildContext context, WebworkFileTab tab) async => true;

  @override
  bool canUndo(WebworkFileTab tab) => false;

  @override
  bool canRedo(WebworkFileTab tab) => false;

  @override
  Future<void> undo(BuildContext context, WebworkFileTab tab) async {}

  @override
  Future<void> redo(BuildContext context, WebworkFileTab tab) async {}

  @override
  void openTodo(String root, String path, String todoId) {}
}

class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// The quest view, as a label.
final _quest = WebworkPaneView(
  id: 'quest',
  title: (tab) => 'Quest ${tab.path}',
  build: (context, tab) => Text('quest ${tab.path}'),
);

WebworkAppState _state() {
  final keys = WebworkKeyController(
    provider: TomMemoryKeyRegistry(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
}

Widget _shell(WebworkAppState state) => MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    );

void main() {
  group('WONETESTA10-K file kinds', () {
    test('WONETESTA10-K1: the kind follows the name, first row winning '
        '[1011]', () {
      expect(webworkFileKindOf('a.webwork.zip'), WebworkFileKind.document);
      expect(webworkFileKindOf('a.webwork.kdbx'), WebworkFileKind.document);
      expect(webworkFileKindOf('a.webwork', isDirectory: true),
          WebworkFileKind.document);
      expect(webworkFileKindOf('notes', isDirectory: true), isNull);
      expect(webworkFileKindOf('todos.q.todo.yaml'), WebworkFileKind.todoFile);
      expect(webworkFileKindOf('README.MD'), WebworkFileKind.markdown);
      expect(webworkFileKindOf('.env'), WebworkFileKind.env);
      expect(webworkFileKindOf('.env.local'), WebworkFileKind.env);
      expect(webworkFileKindOf('test_secrets.env'), WebworkFileKind.env);
      expect(webworkFileKindOf('config.yml'), WebworkFileKind.yaml);
      expect(webworkFileKindOf('a.dart'), WebworkFileKind.text);
    });

    test('WONETESTA10-K2: text or binary is the one question the content '
        'answers [1011]', () {
      expect(webworkFileKindOf('a.bin', head: [0x41, 0x00, 0x42]),
          WebworkFileKind.binary);
      expect(webworkFileKindOf('a.txt', head: 'héllo'.codeUnits),
          WebworkFileKind.binary,
          reason: 'Latin-1 bytes are not UTF-8');
      expect(webworkFileKindOf('a.txt', head: [0xC3, 0xA9]),
          WebworkFileKind.text);
      expect(webworkFileKindOf('a.txt', head: [0xFF, 0xFE, 0x41, 0x00]),
          WebworkFileKind.text,
          reason: 'a UTF-16 byte-order mark');
      expect(webworkFileKindOf('a.txt', head: [0x41, 0xE2, 0x82]),
          WebworkFileKind.text,
          reason: 'a prefix may end inside a character');
      expect(webworkFileKindOf('x.md', head: [0x00]), WebworkFileKind.markdown,
          reason: 'a named kind is never second-guessed by content');
    });

  });

  group('WONETESTA10-L tabs', () {
    test('WONETESTA10-L1: a file opens in the active pane, a second open '
        'reveals it, newTab adds another [1011]', () {
      final state = _state();
      addTearDown(state.dispose);
      final tabs = state.tabs;
      final a = tabs.openFile(root: '/r', path: 'a.md');
      expect(tabs.activeItem, same(a));
      expect(tabs.activeTab, isNull);
      expect(tabs.openFile(root: '/r', path: 'a.md'), same(a));
      expect(tabs.activePane.tabs, hasLength(1));
      tabs.openFile(root: '/r', path: 'a.md', newTab: true);
      expect(tabs.activePane.tabs, hasLength(2));
      expect(a.name, 'a.md');
      expect(tabs.editorOf(a)!.title.value, 'a.md');
    });

    test('WONETESTA10-L2: file and view tabs survive the layout\'s stored '
        'form, a file tab with its view mode [1011]', () async {
      final store = ForgeMemoryStateStore();
      final first = _state()..workspaceHost = _StubHost();
      first.paneViews.register(_quest);
      await restoreWebworkWorkspace(first, store: store);
      first.tabs
        ..openFile(root: '/r', path: 'x/a.md')
        ..openView(viewId: 'quest', root: '/r', path: 'x');
      first.tabs.setViewMode(
        first.tabs.activePane.tabs.first,
        WebworkViewMode.split,
      );
      await first.areaLayout.flushed();
      first.dispose();

      final second = _state()..workspaceHost = _StubHost();
      second.paneViews.register(_quest);
      addTearDown(second.dispose);
      await restoreWebworkWorkspace(second, store: store);
      final tabs = second.tabs.activePane.tabs;
      final file = tabs[0] as WebworkFileTab;
      expect((file.root, file.path, file.viewMode),
          ('/r', 'x/a.md', WebworkViewMode.split));
      final view = tabs[1] as WebworkViewTab;
      expect((view.viewId, view.root, view.path), ('quest', '/r', 'x'));
    });

    test('WONETESTA10-L3: with no browser to say they exist, remembered file '
        'and view tabs are dropped [1011]', () async {
      Map<String, Object?> remembered() => webworkMigrateEditingArea({
        'panes': [
          {
            'weight': 1,
            'active': 1,
            'tabs': [
              {'file': 'a.md', 'root': '/r'},
              {'viewId': 'quest', 'root': '/r', 'folder': 'q'},
            ],
          },
        ],
      });
      final bare = _state();
      addTearDown(bare.dispose);
      await restoreWebworkWorkspace(
        bare,
        store: ForgeMemoryStateStore(initial: {'workspaceLayout': remembered()}),
      );
      expect(bare.tabs.activePane.tabs, isEmpty);

      final hosted = _state()..workspaceHost = _StubHost();
      hosted.paneViews.register(_quest);
      addTearDown(hosted.dispose);
      await restoreWebworkWorkspace(
        hosted,
        store: ForgeMemoryStateStore(initial: {'workspaceLayout': remembered()}),
      );
      expect(hosted.tabs.activePane.tabs, hasLength(2));
      expect(hosted.tabs.activeItem, isA<WebworkViewTab>());
    });

    test('WONETESTA10-L4: Reset pane layout keeps one tab per file [1011]', () {
      final state = _state();
      addTearDown(state.dispose);
      final tabs = state.tabs..openFile(root: '/r', path: 'a');
      tabs.splitRight();
      tabs.openFile(root: '/r', path: 'a');
      expect(tabs.panes, hasLength(2));
      tabs.resetLayout();
      expect(tabs.panes.single.tabs, hasLength(1));
    });
  });

  group('WONETESTA10-H the shell seam', () {
    testWidgets('WONETESTA10-H1: with no host — the browser root, Forge — '
        'there is no Workspace area [1011]', (tester) async {
      final state = _state();
      addTearDown(state.dispose);
      await tester.pumpWidget(_shell(state));
      expect(find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.workspaceTab)), findsNothing);
      expect(find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.explorerTab)), findsOneWidget);
    });

    testWidgets('WONETESTA10-H2: a registered host adds the area and draws '
        'file tabs [1011]', (tester) async {
      final state = _state()..workspaceHost = _StubHost();
      addTearDown(state.dispose);
      await tester.pumpWidget(_shell(state));
      await tester.tap(find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.workspaceTab)));
      await tester.pump();
      expect(find.text('stub area'), findsOneWidget);
      state.tabs.openFile(root: '/r', path: 'notes/a.md');
      await tester.pump();
      expect(find.text('stub file notes/a.md'), findsOneWidget);
      expect(find.text('a.md'), findsWidgets);
    });
  });
}
