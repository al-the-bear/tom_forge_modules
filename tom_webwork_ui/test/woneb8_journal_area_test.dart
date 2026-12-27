/// 07_woneb8 — the Journal area (D8 §11.4, D1 §7.9, D4 §2.1).
///
/// - J1: the personal journal document's journals first, then the other
///   loaded documents'; *New journal* makes one in the personal document;
/// - J2: the journal view: entries newest first by day, with the other
///   journals each is in, and a todo file's todo recorded in `members`;
/// - J3: quick add writes into the home list "Journal entries", made with
///   the first entry, one undo step;
/// - J4: the entry editor writes the title, the text and the entry date;
/// - J5: *Move to todo* (one way) shows the entry migrated; *Remove from
///   journal* removes one membership; *Open in Todo View* opens its list;
/// - J6: deleting a journal removes the memberships naming it, in every
///   open document; the entries stay;
/// - J7: graded none, *New journal* and the journal menu are not offered.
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
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomJournalEntryEditor;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _me = 'mem:/me/journal.webwork';
const _team = 'mem:/team/notes.webwork';
const _meRoot = '10000000-0000-4000-9000-0000000b8800';
const _diary = '20000000-0000-4000-9000-0000000b8800';
const _travel = '30000000-0000-4000-9000-0000000b8800';
const _teamRoot = '40000000-0000-4000-9000-0000000b8800';
const _teamLog = '50000000-0000-4000-9000-0000000b8800';
const _teamList = '60000000-0000-4000-9000-0000000b8800';
const _file = '/work/quest.todo.yaml';

final _now = DateTime(2026, 12, 27, 10);

String _at(int day, int hour) => tomFormatMoment(DateTime(2026, 12, day, hour));

WebworkDocument _personal() => WebworkDocument.of(
  rootId: _meRoot,
  sections: [
    WebworkSection(
      id: _meRoot,
      headline: 'My journal',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_diary), WebworkChild.slot(_travel)],
    ),
    WebworkSection(
      id: _diary,
      headline: 'Diary',
      type: WebworkBodyKind.journal,
      content: {
        'sort': 'newest-first',
        'members': [
          {r'$ref': 'webwork/qx1_aa-release', 'order': _at(25, 9)},
        ],
      },
    ),
    WebworkSection(
      id: _travel,
      headline: 'Travel',
      type: WebworkBodyKind.journal,
      content: const {'icon': 'travel'},
    ),
  ],
);

WebworkDocument _teamDocument() => WebworkDocument.of(
  rootId: _teamRoot,
  sections: [
    WebworkSection(
      id: _teamRoot,
      headline: 'Team',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_teamLog), WebworkChild.slot(_teamList)],
    ),
    WebworkSection(
      id: _teamLog,
      headline: 'Team log',
      type: WebworkBodyKind.journal,
    ),
    WebworkSection(
      id: _teamList,
      headline: 'Notes',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        TomItem(
          id: 'walk',
          headline: 'Walked to the office',
          itemTypes: const [],
          status: TomTodoStatus.none,
          description: 'Cold.\nBright.',
          memberships: [
            TomItemMembership(ref: '$_me#$_diary', order: _at(27, 8)),
            TomItemMembership(ref: '#$_teamLog', order: _at(27, 8)),
          ],
        ),
        TomItem(
          id: 'old',
          headline: 'Older note',
          itemTypes: const [],
          status: TomTodoStatus.none,
          memberships: [
            TomItemMembership(ref: '$_me#$_diary', order: _at(26, 20)),
          ],
        ),
      ]),
    ),
  ],
);

const _fileText = '''# Quest todos.
todos:
  - id: qx1_aa-release
    title: Cut the release
    status: not-started
''';

class _World {
  _World(this.app);
  final WebworkAppState app;
  WebworkDocument get me => app.workspace.documents[_me]!;
  WebworkDocument get team => app.workspace.documents[_team]!;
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
    clock: CalendarClock(now: () => _now, frame: CalendarTimeFrame.device),
  );
  addTearDown(app.dispose);
  app.workspace
    ..openDocument(
      WebworkOpenDocument(locator: _team, document: _teamDocument()),
    )
    ..openDocument(WebworkOpenDocument(locator: _me, document: _personal()));
  app.areaDocuments.adopt(
    WebworkAreaDocuments.defaults.withLocator(
      WebworkAreaDocumentKind.personalJournal,
      _me,
    ),
  );
  app.todoFileStores.set(
    _file,
    TomTodoFileStore(storeId: _file, text: TomMemoryTodoFileText(_fileText)),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body: Row(
            children: [
              SizedBox(width: 320, child: WebworkJournalsPanel(app: app)),
              Expanded(child: WebworkJournalPanel(app: app)),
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

const _diaryRef = WebworkJournalRef(_me, _diary);
const _teamRef = WebworkJournalRef(_team, _teamLog);

Finder _entry(String key) => find.byKey(ValueKey('tom-journal-entry-$key'));

void main() {
  testWidgets('J1: the personal journals first, then the other documents\'; '
      'New journal makes one in the personal document [1227]', (tester) async {
    final w = await _world(tester);
    expect(webworkJournals(w.app), [
      _diaryRef,
      const WebworkJournalRef(_me, _travel),
      _teamRef,
    ]);
    final diaryTop = tester
        .getTopLeft(find.byKey(WebworkJournalsPanel.journalKey(_diaryRef)))
        .dy;
    final teamTop = tester
        .getTopLeft(find.byKey(WebworkJournalsPanel.journalKey(_teamRef)))
        .dy;
    expect(diaryTop, lessThan(teamTop));
    expect(find.text('Other journals'), findsOneWidget);
    await tester.tap(find.byKey(WebworkJournalsPanel.newJournalKey));
    await _settle(tester);
    final journals = webworkJournals(w.app);
    expect(journals, hasLength(4));
    expect(journals[2].locator, _me, reason: 'made in the personal document');
    expect(w.app.journal.selected, journals[2]);
    expect(find.text('Journal'), findsWidgets);
  });

  testWidgets('J2: the view lists the entries newest first by day with the '
      'other journals, and a todo file\'s todo from members [1227]', (
    tester,
  ) async {
    final w = await _world(tester);
    final entries = webworkJournalRows(w.app, _diaryRef);
    expect(entries.map((e) => e.item.entry.id), [
      'walk',
      'old',
      'qx1_aa-release',
    ]);
    expect(entries.last.member, isTrue);
    expect(find.text('Diary'), findsWidgets);
    expect(find.text('3 entries'), findsOneWidget);
    expect(find.text('Walked to the office'), findsOneWidget);
    expect(find.text('Cold.\nBright.'), findsOneWidget);
    expect(find.text('08:00 · also in Team log'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('2026-12-27')).dy,
      lessThan(tester.getTopLeft(find.text('2026-12-26')).dy),
    );
  });

  testWidgets('J3: quick add writes into the home list "Journal entries", '
      'made with the first entry; one undo step [1227]', (tester) async {
    final w = await _world(tester);
    await tester.tap(find.byKey(const Key('tom-journal-new-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tom-journal-quick-title')),
      'Rain',
    );
    await tester.enterText(
      find.byKey(const Key('tom-journal-quick-text')),
      'All *day*.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('tom-journal-quick-add')));
    await _settle(tester);
    final list = w.me.sections.values.singleWhere(
      (s) => s.type == WebworkBodyKind.list && s.headline == 'Journal entries',
    );
    final item = w.me.item(
      w.me.itemIds.firstWhere(
        (id) => id != list.id && w.me.holderOf(id)?.id == list.id,
      ),
    )!;
    expect(item.headline, 'Rain');
    expect(item.description, 'All *day*.');
    expect(item.itemTypes, isEmpty);
    expect(item.memberships.single.ref, '#$_diary');
    expect(item.memberships.single.order, tomFormatMoment(_now));
    expect(find.text('Rain'), findsOneWidget);
    webworkAddJournalEntry(w.app, _diaryRef, title: 'Second', at: _now);
    expect(
      w.me.sections.values.where((s) => s.headline == 'Journal entries'),
      hasLength(1),
    );
    await w.app.undoFor(_me)!.undo();
    await w.app.undoFor(_me)!.undo();
    expect(
      w.me.sections.values.where((s) => s.headline == 'Journal entries'),
      isEmpty,
      reason: 'the first entry with its list was one step',
    );
  });

  testWidgets('J4: the entry editor writes the title, the text and the date '
      '[1227]', (tester) async {
    final w = await _world(tester);
    await tester.tap(find.text('Older note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('tom-journal-entry-title')),
      'Late note',
    );
    await tester.enterText(
      find.byKey(const Key('tom-journal-entry-text')),
      '# Night\nquiet',
    );
    final editor = tester.state(find.byType(TomJournalEntryEditor));
    (editor as dynamic).setDate(DateTime(2026, 12, 24, 22));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tom-journal-entry-save')));
    await _settle(tester);
    final item = w.team.item('old')!;
    expect(item.headline, 'Late note');
    expect(item.description, '# Night\nquiet');
    expect(item.memberships.single.ref, '$_me#$_diary');
    expect(
      item.memberships.single.order,
      tomFormatMoment(DateTime(2026, 12, 24, 22)),
    );
  });

  testWidgets('J5: Move to todo shows the entry migrated; Remove from '
      'journal removes one membership; Open in Todo View opens its list '
      '[1227]', (tester) async {
    final w = await _world(tester);
    await tester.tap(
      find.byKey(const ValueKey('tom-journal-menu-doc:$_team#walk')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('tom-journal-move-to-todo-doc:$_team#walk')),
    );
    await _settle(tester);
    final walk = w.team.item('walk')!;
    expect(walk.hasStoredType(TomItemType.todo), isTrue);
    expect(walk.status, TomTodoStatus.notStarted);
    expect(walk.memberships, hasLength(2));
    expect(
      find.byKey(const ValueKey('tom-journal-migrated-doc:$_team#walk')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('tom-journal-open-in-todos-doc:$_team#walk')),
    );
    await _settle(tester);
    expect(w.app.todos.listKey, '$_team#$_teamList');
    expect(w.app.todos.selectedId, 'walk');

    await tester.tap(
      find.byKey(const ValueKey('tom-journal-remove-doc:$_team#walk')),
    );
    await _settle(tester);
    expect(w.team.item('walk')!.memberships.single.ref, '#$_teamLog');
    expect(
      w.team.item('walk')!.hasStoredType(TomItemType.todo),
      isTrue,
      reason: 'no journal action takes the todo type away',
    );
    expect(_entry('doc:$_team#walk'), findsNothing);
  });

  testWidgets('J6: deleting a journal removes the memberships naming it in '
      'every open document; the entries stay [1227]', (tester) async {
    final w = await _world(tester);
    webworkDeleteJournal(w.app, _diaryRef);
    await _settle(tester);
    expect(w.me.sections.containsKey(_diary), isFalse);
    expect(w.team.item('walk')!.memberships.single.ref, '#$_teamLog');
    expect(w.team.item('old')!.memberships, isEmpty);
    expect(w.team.item('old'), isNotNull, reason: 'the entry stays');
  });

  testWidgets('J7: graded none, New journal and the journal menu are not '
      'offered [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.journal.newJournalButton': TomAuthState.none,
        'tom_webwork_ui.journal.journalOptionsIconButton': TomAuthState.none,
      },
      () async {
        await _world(tester);
        expect(find.byKey(WebworkJournalsPanel.newJournalKey), findsNothing);
        expect(
          find.byKey(WebworkJournalsPanel.menuKey(_diaryRef)),
          findsNothing,
        );
      },
    );
  });
}
