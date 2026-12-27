/// 07_woneb1 — the two views of an item and the Links tab (D2 §2.6, D4
/// §2.1, §2.2).
///
/// - L1: an item's places — its home, its journal, the board that shows it,
///   its calendar days, its dependency and its missing blocker, the contact
///   it names — and a section's embedding elsewhere;
/// - L2: the Links tab in Documents lists the selected item's places, and an
///   entry opens the item in the current area;
/// - L3: the area view contract — Documents registers its view; **Show in
///   its area** opens an item where it is at home; the layout's move-to-area
///   hook asks the registry;
/// - L4: **All fields** opens the generic view over the document's store and
///   writes what it answers as one undoable step; a read-only document
///   writes nothing;
/// - L5: an item of a password section shows no values;
/// - L6: graded none, All fields is not offered and does not run.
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
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomItemHomeKind;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _locator = '/docs/home.webwork';
const _other = '/docs/notes.webwork';
const _idRoot = '0b5a0000-0000-4000-9000-0000000107a1';
const _idList = '0b5a0000-0000-4000-9000-0000000107a2';
const _idJournal = '0b5a0000-0000-4000-9000-0000000107a3';
const _idBoard = '0b5a0000-0000-4000-9000-0000000107a4';
const _idVault = '0b5a0000-0000-4000-9000-0000000107a5';
const _idOtherRoot = '0b5a0000-0000-4000-9000-0000000107b1';

WebworkDocument _home() => WebworkDocument.of(
  rootId: _idRoot,
  sections: [
    WebworkSection(
      id: _idRoot,
      headline: 'Home',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: _idList)),
        WebworkChild(ref: WebworkRef(sectionId: _idJournal)),
        WebworkChild(ref: WebworkRef(sectionId: _idBoard)),
        WebworkChild(ref: WebworkRef(sectionId: _idVault)),
      ],
    ),
    WebworkSection(
      id: _idList,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        TomItem(
          id: 'a',
          headline: 'Stamps',
          due: DateTime.utc(2026, 12, 30),
          reminders: [TomItemReminder(at: '2026-12-29T09:00Z')],
          dependencies: const ['b'],
          blockedBy: const ['zzz'],
          assignees: const [
            TomItemAddress(
              address: 'ann@example.com',
              name: 'Ann',
              contact: 'contacts.webwork#ann-1',
            ),
          ],
          memberships: [TomItemMembership(ref: '#$_idJournal')],
        ),
        TomItem(id: 'b', headline: 'Bread'),
      ]),
    ),
    WebworkSection(
      id: _idJournal,
      headline: 'Diary',
      type: WebworkBodyKind.journal,
    ),
    WebworkSection(
      id: _idBoard,
      headline: 'Sprint board',
      type: WebworkBodyKind.kanban,
      content: {
        'columns': [
          {
            'name': 'Open',
            'match': {'status': 'not-started'},
          },
        ],
      },
    ),
    WebworkSection(
      id: _idVault,
      headline: 'Vault',
      type: WebworkBodyKind.password,
    ),
  ],
);

/// A second document whose root embeds the first's Errands list.
WebworkDocument _notes() => WebworkDocument.of(
  rootId: _idOtherRoot,
  sections: [
    WebworkSection(
      id: _idOtherRoot,
      headline: 'Notes',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(
          ref: WebworkRef(documentLocator: 'home.webwork', sectionId: _idList),
        ),
      ],
    ),
  ],
);

WebworkAppState _session() {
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
  app.workspace
    ..openDocument(
      WebworkOpenDocument(locator: _locator, document: _home()),
      reveal: false,
    )
    ..openDocument(
      WebworkOpenDocument(locator: _other, document: _notes()),
      reveal: false,
    );
  return app;
}

Future<WebworkAppState> _shell(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _session();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  await tester.runAsync(() => app.areaLayout.restore());
  await tester.pumpAndSettle();
  return app;
}

const _a = WebworkItemRef(locator: _locator, itemId: 'a');

void main() {
  test('L1: an item\'s places, and a section embedded elsewhere [1226]', () {
    final documents = {_locator: _home(), _other: _notes()};
    final places = webworkItemPlaces(documents, _a);
    String kinds(WebworkItemPlaceKind kind) => [
      for (final p in places)
        if (p.kind == kind) p.label,
    ].join(', ');

    expect(kinds(WebworkItemPlaceKind.home), 'Errands');
    expect(kinds(WebworkItemPlaceKind.journal), 'Diary');
    expect(kinds(WebworkItemPlaceKind.board), 'Sprint board');
    expect(kinds(WebworkItemPlaceKind.calendarDay), '2026-12-29, 2026-12-30');
    expect(kinds(WebworkItemPlaceKind.dependency), 'Bread');
    expect(kinds(WebworkItemPlaceKind.blocker), 'zzz');
    expect(
      places.singleWhere((p) => p.kind == WebworkItemPlaceKind.blocker).missing,
      isTrue,
    );
    final contact = places.singleWhere(
      (p) => p.kind == WebworkItemPlaceKind.contact,
    );
    expect(contact.label, 'Ann');
    expect(contact.target, isNull);
    expect(
      places
          .singleWhere((p) => p.kind == WebworkItemPlaceKind.dependency)
          .target,
      const WebworkItemRef(locator: _locator, itemId: 'b'),
    );

    // The list section is embedded by the other document's root.
    final list = webworkItemPlaces(
      documents,
      const WebworkItemRef(locator: _locator, itemId: _idList),
    );
    expect(list.first.kind, WebworkItemPlaceKind.home);
    expect(list.first.label, 'Home');
    final embedded = list.singleWhere(
      (p) => p.kind == WebworkItemPlaceKind.document,
    );
    expect(embedded.label, 'Notes');
    expect(embedded.where, _other);
  });

  testWidgets('L2: the Links tab lists the selected item\'s places; an entry '
      'opens it in the current area [1226]', (tester) async {
    final app = await _shell(tester);
    webworkShowDocumentsTab(app, WebworkAreaIds.linksTab);
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkLinksPanel.emptyKey), findsOneWidget);

    final tab = app.tabs.openSection(locator: _locator, sectionId: _idList);
    app.tabs.setPlace(tab, selection: 'a');
    await tester.pumpAndSettle();
    expect(webworkSelectedItem(app), _a);
    expect(find.byKey(const ValueKey('links-heading')), findsOneWidget);
    for (final label in [
      'Errands',
      'Diary',
      'Sprint board',
      '2026-12-30',
      'Bread',
      'zzz',
      'Ann',
      'Journals',
      'Boards',
      'Calendar days',
      'Dependencies',
      'Blocked by',
      'Contacts',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Not found in the open documents'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('links-place-dependency-Bread')),
    );
    await tester.pumpAndSettle();
    expect(app.tabs.activeTab?.sectionId, _idList);
    expect(app.tabs.activeTab?.selection, 'b');
    expect(webworkSelectedItem(app)?.itemId, 'b');
  });

  testWidgets('L3: the area view contract, Show in its area, and the '
      'layout\'s move-to-area hook [1226]', (tester) async {
    final app = await _shell(tester);
    expect(app.itemViews.areas, [
      WebworkTodosIds.area,
      WebworkAreaIds.documents,
    ]);
    // A todo is at home in Todos (07_woneb5); the list section in Documents.
    expect(app.itemViews.homeAreaOf(_a), WebworkTodosIds.area);
    expect(
      app.itemViews.homeAreaOf(
        const WebworkItemRef(locator: _locator, itemId: _idList),
      ),
      WebworkAreaIds.documents,
    );

    final tab = app.tabs.openSection(locator: _locator, sectionId: _idList);
    await tester.pumpAndSettle();
    final editor = app.areaLayout.activeEditor.value!;
    // The hook names the item's home; open there already, the tab carries
    // no move-to-area button.
    expect(app.areaLayout.homeAreaOf!(editor), WebworkAreaIds.documents);
    expect(app.areaLayout.homeAreaOfEditor(editor), isNull);
    expect(tab.sectionId, _idList);

    // An area's own view decides what Show in its area opens.
    final opened = <WebworkItemRef>[];
    app.itemViews.register(
      WebworkAreaItemView(
        areaId: WebworkTodosIds.area,
        isHome: (ref) => ref.itemId == 'a',
        row: (_, ref) => Text('row $ref'),
        open: opened.add,
      ),
    );
    expect(webworkShowInItsArea(app, _a), isTrue);
    expect(opened, [_a]);
    expect(
      webworkShowInItsArea(
        app,
        const WebworkItemRef(locator: _locator, itemId: 'not-there'),
      ),
      isFalse,
      reason: 'no area claims it',
    );
  });

  testWidgets('L4: All fields edits over the document store as one undoable '
      'step; a read-only document writes nothing [1226]', (tester) async {
    final app = await _shell(tester);
    final document = app.workspace.documents[_locator]!;
    final view = webworkItemForView(app, _a)!;
    expect(view.home.kind, TomItemHomeKind.document);
    expect(view.home.heldFields, TomFieldSet.all);
    expect(
      view.item.types(view.typeContext),
      contains(TomItemType.journalEntry),
      reason: 'computed from its membership in the Diary journal',
    );

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold();
          },
        ),
      ),
    );
    final done = webworkShowAllFields(context, app, _a);
    await tester.pumpAndSettle();
    expect(find.text('All fields'), findsOneWidget);
    expect(find.text('Not stored in documents'), findsNothing);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('item-field-title')),
        matching: find.byType(TextField),
      ),
      'Stamps and envelopes',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('generic-item-save')));
    await tester.pumpAndSettle();
    expect(await done, isTrue);
    expect(document.item('a')!.headline, 'Stamps and envelopes');
    expect(app.undoFor(_locator)!.canUndo, isTrue);
    await app.undo(_locator);
    expect(document.item('a')!.headline, 'Stamps');

    app.setReadOnly(_locator, true);
    expect(webworkItemForView(app, _a)!.home.readOnly, isTrue);
    final again = webworkShowAllFields(context, app, _a);
    await tester.pumpAndSettle();
    expect(
      find.text('The item\'s home is read-only: nothing can be changed here.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('generic-item-cancel')));
    await tester.pumpAndSettle();
    expect(await again, isFalse);
  });

  test('L5: an item of a password section shows no values [1226]', () {
    final app = _session();
    addTearDown(app.dispose);
    expect(
      webworkItemForView(
        app,
        const WebworkItemRef(locator: _locator, itemId: _idVault),
      )!.concealValues,
      isTrue,
    );
    expect(webworkItemForView(app, _a)!.concealValues, isFalse);
  });

  testWidgets('L6: graded none, All fields is not offered and does not run '
      '[1226]', (tester) async {
    await withAuthGrades(
      {'tom_webwork_ui.items.allFieldsButton': TomAuthState.none},
      () async {
        final app = await _shell(tester);
        webworkShowDocumentsTab(app, WebworkAreaIds.linksTab);
        final tab = app.tabs.openSection(locator: _locator, sectionId: _idList);
        app.tabs.setPlace(tab, selection: 'a');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('links-all-fields')), findsNothing);
        final context = tester.element(find.byType(WebworkLinksPanel));
        expect(await webworkShowAllFields(context, app, _a), isFalse);
      },
    );
  });
}
