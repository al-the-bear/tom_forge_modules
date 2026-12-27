/// 07_woneb7 — the Reminders area and the smart lists (D8 §11.1–§11.3,
/// D1 §7.11, D4 §2.1).
///
/// - R1: the five built-in smart lists over what the area gathers, a todo
///   file's dated todo among them, each with its count; the badge counts
///   Today;
/// - R2: a built-in list's filters narrow it; a user smart list (a
///   `smartlist` section) evaluates its condition, its filters and its sort,
///   and its filters are written into its section, one undo step;
/// - R3: the lists holding reminders, with their colour; a list shows its
///   reminders;
/// - R4: a row's checkbox completes its item with its repetition, the
///   editor writes what it edits, *Move to Todos* replaces the type — each
///   one undo step in the document;
/// - R5: "Duplicate as new smart list" makes a smart-list section with the
///   list's condition and filters;
/// - R6: the Todos area shows the smart lists too;
/// - R7: graded none, Duplicate and the row menu are not offered.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _doc = 'mem:/w/home.webwork';
const _root = '10000000-0000-4000-9000-0000000b7700';
const _errands = '20000000-0000-4000-9000-0000000b7700';
const _chores = '30000000-0000-4000-9000-0000000b7700';
const _smart = '40000000-0000-4000-9000-0000000b7700';
const _file = '/work/quest.todo.yaml';

final _now = DateTime(2026, 12, 27, 10);

const _fileText = '''# Quest todos.
todos:
  - id: qx1_aa-release
    title: Cut the release
    status: not-started
    due: 2026-12-27
''';

WebworkDocument _document() => WebworkDocument.of(
  rootId: _root,
  sections: [
    WebworkSection(
      id: _root,
      headline: 'Home',
      type: WebworkBodyKind.container,
      children: [
        WebworkChild.slot(_errands),
        WebworkChild.slot(_chores),
        WebworkChild.slot(_smart),
      ],
    ),
    WebworkSection(
      id: _errands,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      presentation: const WebworkPresentation(colour: '#FF0000', icon: 'cart'),
      children: [
        WebworkChild.inline(
          TomItem(
            id: 'stamps',
            headline: 'Buy stamps',
            itemTypes: ['reminder'],
            due: DateTime.utc(2026, 12, 26),
            tags: ['post'],
          ),
        ),
        WebworkChild.inline(
          TomItem(
            id: 'feed',
            headline: 'Feed the cat',
            itemTypes: ['reminder'],
            due: DateTime.utc(2026, 12, 27),
            repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily),
          ),
        ),
        WebworkChild.inline(
          TomItem(
            id: 'call',
            headline: 'Call Ada',
            itemTypes: ['reminder'],
            reminders: [
              TomItemReminder(at: tomFormatMoment(DateTime(2026, 12, 29, 9))),
            ],
          )..flag = true,
        ),
        WebworkChild.inline(
          TomItem(
            id: 'done',
            headline: 'Posted the parcel',
            itemTypes: ['reminder'],
            due: DateTime.utc(2026, 12, 20),
            status: TomTodoStatus.completed,
          ),
        ),
      ],
    ),
    WebworkSection(
      id: _chores,
      headline: 'Chores',
      type: WebworkBodyKind.list,
      children: [WebworkChild.inline(TomItem(id: 'sweep', headline: 'Sweep'))],
    ),
    WebworkSection(
      id: _smart,
      headline: 'Post office',
      type: WebworkBodyKind.smartlist,
      content: const {
        'match': {
          'status': ['not-started'],
        },
        'filters': {
          'tags': ['post'],
        },
        'sort': 'due',
      },
    ),
  ],
);

class _World {
  _World(this.app);
  final WebworkAppState app;
  WebworkDocument get document => app.workspace.documents[_doc]!;
}

WebworkAppState _app() {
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
    clock: CalendarClock(now: () => _now, frame: CalendarTimeFrame.device),
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: _doc, document: _document()),
  );
  app.todoFileStores.set(
    _file,
    TomTodoFileStore(storeId: _file, text: TomMemoryTodoFileText(_fileText)),
  );
  return app;
}

Future<_World> _world(WidgetTester tester, {bool todos = false}) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _app();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 340,
                child: Column(
                  children: [
                    Expanded(
                      child: todos
                          ? WebworkTodosListsPanel(app: app)
                          : WebworkRemindersListsPanel(app: app),
                    ),
                    SizedBox(
                      height: 100,
                      child: WebworkRemindersSearchPanel(app: app),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: todos
                    ? WebworkTodosPanel(app: app)
                    : WebworkRemindersPanel(app: app),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return _World(app);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

Finder _entry(WebworkSmartListRef ref) =>
    find.byKey(WebworkSmartListEntries.entryKey(ref));

const _today = WebworkSmartListRef.builtIn(TomBuiltInSmartList.today);
Finder _row(String id) => find.byKey(ValueKey('tom-reminder-row-$id'));

List<String> _ids(WebworkAppState app, WebworkSmartListRef ref) => [
  for (final item in webworkSmartListItemsOf(
    app,
    WebworkRemindersIds.area,
    ref,
    app.reminders.filtersOf(app, ref),
    now: _now,
  ))
    item.entry.id,
];

void main() {
  testWidgets('R1: the five smart lists, a todo file\'s dated todo among '
      'them; the badge counts Today [1227]', (tester) async {
    final w = await _world(tester);
    final app = w.app;
    expect(_ids(app, _today), ['stamps', 'feed', 'qx1_aa-release']);
    expect(
      _ids(
        app,
        const WebworkSmartListRef.builtIn(TomBuiltInSmartList.scheduled),
      ),
      ['stamps', 'feed', 'call', 'qx1_aa-release'],
    );
    expect(
      _ids(app, const WebworkSmartListRef.builtIn(TomBuiltInSmartList.flagged)),
      ['call'],
    );
    expect(
      _ids(app, const WebworkSmartListRef.builtIn(TomBuiltInSmartList.all)),
      ['stamps', 'feed', 'call', 'qx1_aa-release'],
    );
    expect(
      _ids(
        app,
        const WebworkSmartListRef.builtIn(TomBuiltInSmartList.completed),
      ),
      ['done'],
    );
    for (final list in TomBuiltInSmartList.values) {
      expect(_entry(WebworkSmartListRef.builtIn(list)), findsOneWidget);
    }
    expect(
      find.descendant(of: _entry(_today), matching: find.text('3')),
      findsOneWidget,
    );
    expect(app.dueRemindersBadge.value, 3);
    // Today is shown first: its rows.
    expect(_row('stamps'), findsOneWidget);
    expect(_row('sweep'), findsNothing, reason: 'nothing rings: not listed');
  });

  testWidgets('R2: a built-in list\'s filters narrow it; a user smart list '
      'evaluates its section; its filters are written there [1227]', (
    tester,
  ) async {
    final w = await _world(tester);
    final app = w.app;
    app.reminders.setFilters(
      app,
      _today,
      const TomSmartListFilters(tags: ['post']),
    );
    await _settle(tester);
    expect(_ids(app, _today), ['stamps']);
    expect(
      find.byKey(const ValueKey('tom-smart-list-chip-tags-post')),
      findsOneWidget,
    );
    app.reminders.setFilters(app, _today, const TomSmartListFilters());

    const smart = WebworkSmartListRef.section(_doc, _smart);
    expect(_ids(app, smart), ['stamps']);
    await tester.tap(_entry(smart));
    await _settle(tester);
    expect(find.text('Post office'), findsWidgets);
    app.reminders.setFilters(app, smart, const TomSmartListFilters());
    expect(
      w.document.sections[_smart]!.content.containsKey('filters'),
      isFalse,
    );
    // Every not-started item, by due date: the condition alone.
    expect(_ids(app, smart), [
      'stamps',
      'qx1_aa-release',
      'feed',
      'call',
      'sweep',
    ]);
    await w.app.undoFor(_doc)!.undo();
    expect(w.document.sections[_smart]!.content['filters'], {
      'tags': ['post'],
    });
  });

  testWidgets('R3: the lists holding reminders, with their colour; a list '
      'shows its reminders [1227]', (tester) async {
    final w = await _world(tester);
    final key = WebworkRemindersListsPanel.listKey('$_doc#$_errands');
    expect(find.byKey(key), findsOneWidget);
    expect(
      find.byKey(WebworkRemindersListsPanel.listKey('$_doc#$_chores')),
      findsNothing,
    );
    final icon = tester.widget<Icon>(
      find.descendant(of: find.byKey(key), matching: find.byType(Icon)),
    );
    expect(icon.icon, Icons.shopping_cart_outlined);
    expect(icon.color, const Color(0xFFFF0000));
    await tester.tap(find.byKey(key));
    await _settle(tester);
    expect(w.app.reminders.listKey, '$_doc#$_errands');
    for (final id in ['stamps', 'feed', 'call', 'done']) {
      expect(_row(id), findsOneWidget, reason: id);
    }
  });

  testWidgets('R4: the checkbox completes with the repetition, the editor '
      'writes its fields, Move to Todos replaces the type [1227]', (
    tester,
  ) async {
    final w = await _world(tester);
    await tester.tap(find.byKey(const ValueKey('tom-reminder-row-check-feed')));
    await _settle(tester);
    final feed = w.document.item('feed')!;
    expect(feed.status, TomTodoStatus.waitingForRepeat);
    expect(feed.repeatCount, 1);
    await w.app.undoFor(_doc)!.undo();
    expect(w.document.item('feed')!.status, TomTodoStatus.notStarted);

    await tester.tap(_row('stamps'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tom-reminder-editor-title')),
      'Buy stamps and envelopes',
    );
    await tester.tap(find.byKey(const Key('tom-reminder-editor-flag')));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('tom-reminder-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-reminder-editor-save')));
    await tester.pumpAndSettle();
    await _settle(tester);
    final stamps = w.document.item('stamps')!;
    expect(stamps.headline, 'Buy stamps and envelopes');
    expect(stamps.flag, isTrue);

    await tester.tap(find.byKey(WebworkSmartListPane.menuKey('stamps')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('webwork-reminders-move-stamps')),
    );
    await tester.pumpAndSettle();
    await _settle(tester);
    final moved = w.document.item('stamps')!;
    expect(moved.hasStoredType(TomItemType.todo), isTrue);
    expect(moved.hasStoredType(TomItemType.reminder), isFalse);
  });

  testWidgets('R5: Duplicate as new smart list makes a smart-list section '
      'with the condition and the filters [1227]', (tester) async {
    final w = await _world(tester);
    w.app.reminders.setFilters(
      w.app,
      const WebworkSmartListRef.builtIn(TomBuiltInSmartList.flagged),
      const TomSmartListFilters(tags: ['post']),
    );
    w.app.reminders.showSmartList(
      const WebworkSmartListRef.builtIn(TomBuiltInSmartList.flagged),
    );
    await _settle(tester);
    final before = w.document.sections.length;
    await tester.tap(find.byKey(const Key('tom-smart-list-duplicate')));
    await _settle(tester);
    expect(w.document.sections.length, before + 1);
    final created = w.document.sections.values.lastWhere(
      (s) => s.type == WebworkBodyKind.smartlist && s.id != _smart,
    );
    expect(created.headline, 'Flagged (copy)');
    expect(created.content['filters'], {
      'tags': ['post'],
      'flagged': true,
    });
    expect(created.content['match'], isA<Map<dynamic, dynamic>>());
    expect(w.app.reminders.smartList?.sectionId, created.id);
  });

  testWidgets('R6: the Todos area lists the smart lists and shows one '
      '[1227]', (tester) async {
    final w = await _world(tester, todos: true);
    final flagged = const WebworkSmartListRef.builtIn(
      TomBuiltInSmartList.flagged,
    );
    expect(_entry(flagged), findsOneWidget);
    expect(
      _entry(const WebworkSmartListRef.section(_doc, _smart)),
      findsOneWidget,
    );
    await tester.tap(_entry(flagged));
    await _settle(tester);
    expect(w.app.todos.view, WebworkTodosView.smartList);
    expect(_row('call'), findsOneWidget);
    expect(_row('stamps'), findsNothing);
  });

  testWidgets('R7: graded none, Duplicate and the row menu are not offered '
      '[1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.reminders.duplicateButton': TomAuthState.none,
        'tom_webwork_ui.reminders.rowMenuIconButton': TomAuthState.none,
      },
      () async {
        await _world(tester);
        expect(find.byIcon(Icons.copy_all_outlined), findsNothing);
        expect(
          find.byKey(WebworkSmartListPane.menuKey('stamps')),
          findsNothing,
        );
      },
    );
  });
}
