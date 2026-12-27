/// 07_woneb5 — the Todos area (D8 §11.6, D4 §2.1).
///
/// - T1: the aggregate: a group per list and per todo file, reminders
///   without a category in their own group, one with a category under its
///   list;
/// - T2: one list: its home items and its members, each marked;
/// - T3: the Types tab hides a type; the type as the first level;
/// - T4: tags, categories and search narrow the rows; Clear filters;
/// - T5: a document item edited in its row — the checkbox, *Move to
///   Reminders*, *Make todo* — one undo step each in its document;
/// - T6: a todo file's item written through the file's store, its layout
///   kept;
/// - T7: graded none, the menu, the type switch and *Make todo* are not
///   offered;
/// - T8: a todo is at home in Todos: *Show in its area* opens its list with
///   it selected.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _doc = 'mem:/w/plan.webwork';
const _root = '10000000-0000-4000-9000-0000000b5500';
const _listA = '20000000-0000-4000-9000-0000000b5500';
const _listB = '30000000-0000-4000-9000-0000000b5500';
const _file = '/work/tasks.todo.yaml';

const _fileText = '''# The garden.
todos:
  - id: tf1_aa-weed
    title: Weed the paths   # by hand
    status: not-started
''';

WebworkDocument _document() => WebworkDocument.of(
  rootId: _root,
  sections: [
    WebworkSection(
      id: _root,
      headline: 'Plan',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_listA), WebworkChild.slot(_listB)],
    ),
    WebworkSection(
      id: _listA,
      headline: 'List A',
      type: WebworkBodyKind.list,
      children: [
        WebworkChild.inline(
          TomItem(id: 'a1', headline: 'Buy seeds', tags: ['home']),
        ),
        WebworkChild.inline(
          TomItem(id: 'a2', headline: 'Call Ada', itemTypes: ['reminder']),
        ),
        WebworkChild.inline(
          TomItem(
            id: 'a3',
            headline: 'Send the report',
            itemTypes: ['reminder'],
            categories: ['work'],
          ),
        ),
      ],
    ),
    WebworkSection(
      id: _listB,
      headline: 'List B',
      type: WebworkBodyKind.list,
      children: [
        WebworkChild.inline(
          TomItem(
            id: 'b1',
            headline: 'Mend the fence',
            memberships: const [TomItemMembership(ref: '#$_listA')],
          ),
        ),
      ],
    ),
  ],
);

class _World {
  _World(this.app, this.fileText);
  final WebworkAppState app;
  final TomMemoryTodoFileText fileText;
  WebworkDocument get document => app.workspace.documents[_doc]!;
}

Future<_World> _world(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
  );
  addTearDown(app.dispose);
  app.workspace.openDocument(
    WebworkOpenDocument(locator: _doc, document: _document()),
  );
  final text = TomMemoryTodoFileText(_fileText);
  app.todoFileStores.set(_file, TomTodoFileStore(storeId: _file, text: text));
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 320,
                child: Column(
                  children: [
                    SizedBox(
                      height: 260,
                      child: WebworkTodosListsPanel(app: app),
                    ),
                    SizedBox(
                      height: 260,
                      child: WebworkTodosTypesPanel(app: app),
                    ),
                    SizedBox(
                      height: 200,
                      child: WebworkTodosTagsPanel(app: app),
                    ),
                    SizedBox(
                      height: 160,
                      child: WebworkTodosSearchPanel(app: app),
                    ),
                  ],
                ),
              ),
              Expanded(child: WebworkTodosPanel(app: app)),
            ],
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return _World(app, text);
}

/// Lets the stores' reads (real futures) land and the frames follow.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

Finder _row(String id) => find.byWidgetPredicate(
  (w) => w is WebworkTodoItemRow && w.item.entry.id == id,
);
Finder _group(String key) => find.byKey(WebworkTodosPanel.groupKey(key));

Future<void> _menu(WidgetTester tester, String id, String entry) async {
  await tester.tap(find.byKey(WebworkTodoItemRow.menuKey(id)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(entry)));
  await tester.pumpAndSettle();
  await _settle(tester);
}

void main() {
  testWidgets('T1: the aggregate groups by list and file; a reminder without '
      'a category in its own group [1227]', (tester) async {
    await _world(tester);
    expect(_group('$_doc#$_listA'), findsOneWidget);
    expect(_group('$_doc#$_listB'), findsOneWidget);
    expect(_group('file:$_file'), findsOneWidget);
    expect(_group('type:reminder'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WebworkTodosPanel),
        matching: find.text('Reminders'),
      ),
      findsOneWidget,
    );
    for (final id in ['a1', 'a2', 'a3', 'b1', 'tf1_aa-weed']) {
      expect(_row(id), findsOneWidget, reason: id);
    }
    // a2 sits under Reminders, a3 (a category) under List A: the reminders
    // group comes after List B alphabetically, List A first.
    final a3 = tester.getTopLeft(_row('a3')).dy;
    final listB = tester.getTopLeft(_group('$_doc#$_listB')).dy;
    final reminders = tester.getTopLeft(_group('type:reminder')).dy;
    final a2 = tester.getTopLeft(_row('a2')).dy;
    expect(a3, lessThan(listB));
    expect(a2, greaterThan(reminders));
    // The Lists tab: All lists, both sections and the file.
    expect(
      find.byKey(WebworkTodosListsPanel.listKey('$_doc#$_listA')),
      findsOneWidget,
    );
    expect(
      find.byKey(WebworkTodosListsPanel.listKey('file:$_file')),
      findsOneWidget,
    );
  });

  testWidgets('T2: one list shows its home items and its members, '
      'marked [1227]', (tester) async {
    await _world(tester);
    await tester.tap(
      find.byKey(WebworkTodosListsPanel.listKey('$_doc#$_listA')),
    );
    await tester.pumpAndSettle();
    for (final id in ['a1', 'a2', 'a3', 'b1']) {
      expect(_row(id), findsOneWidget, reason: id);
    }
    expect(_row('tf1_aa-weed'), findsNothing);
    Icon mark(String id) =>
        tester.widget<Icon>(find.byKey(WebworkTodoItemRow.markKey(id)));
    expect(mark('a1').icon, Icons.home_outlined);
    expect(mark('b1').icon, Icons.link);
    expect(
      find.byTooltip('A member of this list, at home in List B'),
      findsOneWidget,
    );
  });

  testWidgets('T3: the Types tab hides a type; the type as the first level '
      '[1227]', (tester) async {
    final world = await _world(tester);
    await tester.tap(find.byKey(WebworkTodosTypesPanel.typeKey('reminder')));
    await tester.pumpAndSettle();
    expect(_row('a2'), findsNothing);
    expect(_row('a3'), findsNothing);
    expect(_row('a1'), findsOneWidget);
    await tester.tap(find.byKey(WebworkTodosTypesPanel.typeKey('reminder')));
    await tester.tap(find.byKey(WebworkTodosTypesPanel.typeFirstKey));
    await tester.pumpAndSettle();
    expect(world.app.todos.view, WebworkTodosView.typeTree);
    expect(_group('todo/$_doc#$_listA'), findsOneWidget);
    expect(_group('reminder/$_doc#$_listA'), findsOneWidget);
    expect(find.text('Reminders · List A'), findsOneWidget);
  });

  testWidgets('T4: tags, categories and search narrow the rows [1227]', (
    tester,
  ) async {
    await _world(tester);
    await tester.tap(find.byKey(WebworkTodosTagsPanel.tagKey('home')));
    await tester.pumpAndSettle();
    expect(_row('a1'), findsOneWidget);
    expect(_row('b1'), findsNothing);
    await tester.tap(find.byKey(WebworkTodosTagsPanel.tagKey('home')));
    await tester.tap(find.byKey(WebworkTodosTagsPanel.categoryKey('work')));
    await tester.pumpAndSettle();
    expect(_row('a3'), findsOneWidget);
    expect(_row('a1'), findsNothing);
    await tester.tap(find.byKey(WebworkTodosTagsPanel.categoryKey('work')));
    await tester.enterText(
      find.byKey(WebworkTodosSearchPanel.fieldKey),
      'weed',
    );
    await tester.pumpAndSettle();
    expect(_row('tf1_aa-weed'), findsOneWidget);
    expect(_row('a1'), findsNothing);
    await tester.tap(find.byKey(WebworkTodosSearchPanel.clearKey));
    await tester.pumpAndSettle();
    expect(_row('a1'), findsOneWidget);
  });

  testWidgets('T5: a document item edited in its row, one undo step each '
      '[1227]', (tester) async {
    final world = await _world(tester);
    await tester.tap(find.byKey(const Key('todo-done-a1')));
    await _settle(tester);
    expect(world.document.item('a1')!.isDone, isTrue);
    expect(world.app.undoFor(_doc)!.canUndo, isTrue);
    await world.app.undoFor(_doc)!.undo();
    await _settle(tester);
    expect(world.document.item('a1')!.isDone, isFalse);

    await _menu(tester, 'b1', 'webwork-todos-move-to-reminders-b1');
    expect(world.document.item('b1')!.itemTypes, ['reminder']);
    await _menu(tester, 'a2', 'webwork-todos-make-todo-a2');
    expect(world.document.item('a2')!.itemTypes, ['reminder', 'todo']);

    await _menu(tester, 'a1', 'webwork-todos-status-a1-blocked');
    expect(world.document.item('a1')!.status, TomTodoStatus.blocked);
  });

  testWidgets('T6: a todo file\'s item is written through the file\'s store, '
      'its layout kept [1227]', (tester) async {
    final world = await _world(tester);
    await tester.tap(find.byKey(const Key('todo-done-tf1_aa-weed')));
    await _settle(tester);
    expect(world.fileText.text, contains('status: completed'));
    expect(world.fileText.text, contains('# The garden.'));
    expect(world.fileText.text, contains('# by hand'));
    // A todo file stores no item types: no Move to Reminders.
    await tester.tap(find.byKey(WebworkTodoItemRow.menuKey('tf1_aa-weed')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('webwork-todos-move-to-reminders-tf1_aa-weed')),
      findsNothing,
    );
  });

  testWidgets('T7: graded none, the menu, the type switch and Make todo are '
      'not offered [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.todos.typeFirstSwitch': TomAuthState.none,
        'tom_webwork_ui.todos.makeTodoButton': TomAuthState.none,
      },
      () async {
        await _world(tester);
        expect(find.byKey(WebworkTodosTypesPanel.typeFirstKey), findsNothing);
        await tester.tap(find.byKey(WebworkTodoItemRow.menuKey('a2')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('webwork-todos-make-todo-a2')),
          findsNothing,
        );
      },
    );
    await withAuthGrades(
      {'tom_webwork_ui.todos.rowMenuIconButton': TomAuthState.none},
      () async {
        await _world(tester);
        expect(find.byKey(WebworkTodoItemRow.menuKey('a1')), findsNothing);
      },
    );
  });

  testWidgets('T8: a todo is at home in Todos; Show in its area opens its '
      'list with it selected [1227]', (tester) async {
    final world = await _world(tester);
    final app = world.app;
    // The area layout registers the areas' item views.
    expect(app.areaLayout.areaById(WebworkTodosIds.area), isNotNull);
    const ref = WebworkItemRef(locator: _doc, itemId: 'a1');
    expect(app.itemViews.homeAreaOf(ref), WebworkTodosIds.area);
    expect(webworkShowInItsArea(app, ref), isTrue);
    expect(app.areaLayout.activeArea.id, WebworkTodosIds.area);
    expect(app.todos.view, WebworkTodosView.list);
    expect(app.todos.listKey, '$_doc#$_listA');
    expect(app.todos.selectedId, 'a1');
    // A list item without the todo type stays at home in Documents.
    expect(
      app.itemViews.homeAreaOf(
        const WebworkItemRef(locator: _doc, itemId: 'a2'),
      ),
      WebworkAreaIds.documents,
    );
  });
}
