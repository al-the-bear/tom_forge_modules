/// 07_woneb10 — the Contacts area and the contacts section (D41 §4, §5, §7).
///
/// - K1: the sources — the contacts document's sections first, then the
///   other documents'; the Contacts tab lists them with their contacts and
///   chooses one;
/// - K2: Groups lists the section's groups with their counts and filters;
///   Search finds a contact in every section and shows it;
/// - K3: the middle panel draws the section shown; a contact is viewed,
///   edited and saved into its record, one undoable step;
/// - K4: a new contact is written; Delete asks and removes it;
/// - K5: import (pasted text where the host has no file dialog) shows the
///   review and applies; export goes through the host's Save as;
/// - K6: Links lists the items naming the contact, and Link to contact
///   writes the reference into an item holding its address; the item's own
///   Links tab resolves its contact;
/// - K7: the people offers carry the reference relative to the item's
///   document; Add to contacts copies a contact of another document;
/// - K8: read-only, the section shows no editing; graded none, Delete and
///   Add to contacts are not offered; the area is registered.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _contactsDoc = 'mem:/w/contacts.webwork';
const _project = 'mem:/w/projects/apollo.webwork';
const _root = '10000000-0000-4000-9000-0000000b1000';
const _people = '20000000-0000-4000-9000-0000000b1000';
const _projectRoot = '30000000-0000-4000-9000-0000000b1000';
const _team = '40000000-0000-4000-9000-0000000b1000';
const _tasks = '50000000-0000-4000-9000-0000000b1000';

final _now = DateTime(2026, 12, 27, 10);

const _ada = Contact(
  uid: 'urn:uuid:ada',
  fn: ContactValue('Ada Lovelace'),
  email: [ContactEntry('ada@example.org')],
  categories: [
    ContactEntry(['Math']),
  ],
);
const _bob = Contact(
  uid: 'urn:uuid:bob',
  fn: ContactValue('Bob Builder'),
  tel: [ContactEntry('555-0100')],
);
const _cara = Contact(
  uid: 'urn:uuid:cara',
  fn: ContactValue('Cara Pilot'),
  email: [ContactEntry('cara@apollo.example')],
);

Map<String, Object?> _body(List<Contact> contacts) =>
    const ContactsSectionCodec().encode(contacts);

WebworkDocument _contactsDocument() => WebworkDocument.of(
  rootId: _root,
  sections: [
    WebworkSection(
      id: _root,
      headline: 'Contacts',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_people)],
    ),
    WebworkSection(
      id: _people,
      headline: 'People',
      type: WebworkBodyKind.contacts,
      content: _body([_ada, _bob]),
    ),
  ],
);

WebworkDocument _projectDocument() => WebworkDocument.of(
  rootId: _projectRoot,
  sections: [
    WebworkSection(
      id: _projectRoot,
      headline: 'Apollo',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_team), WebworkChild.slot(_tasks)],
    ),
    WebworkSection(
      id: _team,
      headline: 'Team',
      type: WebworkBodyKind.contacts,
      content: _body([_cara]),
    ),
    WebworkSection(
      id: _tasks,
      headline: 'Tasks',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        TomItem(
          id: 'review',
          headline: 'Review the plan',
          itemTypes: const ['todo'],
          assignees: const [
            TomItemAddress(
              address: 'ada@example.org',
              name: 'Ada',
              contact: '../contacts.webwork#urn:uuid:ada',
            ),
          ],
        ),
        TomItem(
          id: 'mail',
          headline: 'Mail Ada the minutes',
          itemTypes: const ['todo'],
          assignees: const [TomItemAddress(address: 'ADA@example.org')],
        ),
        TomItem(id: 'other', headline: 'Water the plants'),
      ]),
    ),
  ],
);

class _SaveAs implements WebworkAttachmentActions {
  final saved = <WebworkAttachmentFile>[];

  @override
  Future<void> openExternally(WebworkAttachmentFile file) async {}

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async {
    saved.add(file);
    return '/tmp-free/${file.name}';
  }
}

class _Actions extends _SaveAs implements WebworkShellActions {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<WebworkAppState> _app(WidgetTester tester) async {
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
  app.registry.register(
    WebworkBodyKind.contacts.bodyType,
    (context, data) => WebworkContactsSectionBody(data: data),
  );
  app.workspace
    ..openDocument(
      WebworkOpenDocument(locator: _project, document: _projectDocument()),
    )
    ..openDocument(
      WebworkOpenDocument(locator: _contactsDoc, document: _contactsDocument()),
    );
  await tester.runAsync(
    () => app.areaDocuments.choose(
      WebworkAreaDocumentKind.contacts,
      _contactsDoc,
    ),
  );
  return app;
}

Future<void> _pump(
  WidgetTester tester,
  WebworkAppState app,
  Widget child,
) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(body: child),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

Widget _area(WebworkAppState app, Widget left) => Row(
  children: [
    SizedBox(width: 320, child: left),
    Expanded(child: WebworkContactsAreaPanel(app: app)),
  ],
);

List<Contact> _contactsIn(WebworkAppState app, String locator, String id) =>
    webworkContactsOf(app.workspace.documents[locator]!.sections[id]!);

void main() {
  testWidgets('K1: the contacts document first, then the other documents\' '
      'sections; the Contacts tab chooses [1227]', (tester) async {
    final app = await _app(tester);
    expect(webworkContactsSources(app).map((s) => s.key), [
      '$_contactsDoc#$_people',
      '$_project#$_team',
    ]);
    app.areaLayout.selectArea(WebworkContactsIds.area);
    await _pump(tester, app, _area(app, WebworkContactsPanel(app: app)));
    for (final key in ['$_contactsDoc#$_people', '$_project#$_team']) {
      expect(find.byKey(WebworkContactsPanel.sourceKey(key)), findsOneWidget);
    }
    expect(find.text('Apollo'), findsOneWidget, reason: 'its document');
    await tester.tap(
      find.byKey(
        WebworkContactsPanel.contactKey('$_project#$_team', _cara.uid),
      ),
    );
    await _settle(tester);
    expect(webworkShownContactsSource(app)?.sectionId, _team);
    expect(app.contactsArea.selection.uid, _cara.uid);
    final hosted = tester.widget<WebworkHostedSection>(
      find.byType(WebworkHostedSection),
    );
    expect(hosted.sectionId, _team);
    expect(find.byKey(const Key('tom-contact-view')), findsOneWidget);
  });

  testWidgets('K2: Groups counts and filters; Search finds across sections '
      '[1227]', (tester) async {
    final app = await _app(tester);
    await _pump(tester, app, WebworkContactGroupsPanel(app: app));
    expect(find.text('Math'), findsOneWidget);
    await tester.tap(find.byKey(WebworkContactGroupsPanel.groupKey('Math')));
    await tester.pump();
    expect(app.contactsArea.selection.group, 'Math');

    await _pump(tester, app, WebworkContactSearchPanel(app: app));
    await tester.enterText(
      find.byKey(WebworkContactSearchPanel.fieldKey),
      'apollo',
    );
    await tester.pump();
    final result = find.byKey(
      WebworkContactSearchPanel.resultKey('$_project#$_team', _cara.uid),
    );
    expect(result, findsOneWidget);
    expect(find.text('Ada Lovelace'), findsNothing);
    await tester.tap(result);
    await tester.pump();
    expect(webworkShownContactsSource(app)?.sectionId, _team);
    expect(app.contactsArea.selection.uid, _cara.uid);
  });

  testWidgets('K3: a contact is viewed, edited and saved into its record '
      '[1227]', (tester) async {
    final app = await _app(tester);
    app.areaLayout.selectArea(WebworkContactsIds.area);
    await _pump(tester, app, WebworkContactsAreaPanel(app: app));
    expect(find.byKey(WebworkContactsSectionBody.emptyKey), findsOneWidget);
    app.contactsArea.show('$_contactsDoc#$_people', uid: _ada.uid);
    await _settle(tester);
    expect(find.byKey(const Key('tom-contact-view-name')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-contact-view-edit')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('tom-contact-editor-title')),
      'Countess',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('tom-contact-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-contact-editor-save')));
    await _settle(tester);
    final ada = _contactsIn(app, _contactsDoc, _people).first;
    expect(ada.title?.value, 'Countess');
    expect(ada.rev, isNotNull);
    expect(app.workspace.isDirty(_contactsDoc), isTrue);
    expect(find.text('Countess'), findsOneWidget, reason: 'viewed again');
  });

  testWidgets('K4: a new contact is written; Delete asks and removes [1227]', (
    tester,
  ) async {
    final app = await _app(tester);
    app.areaLayout.selectArea(WebworkContactsIds.area);
    await _pump(tester, app, WebworkContactsAreaPanel(app: app));
    await tester.tap(find.byKey(const Key('tom-contact-list-new')));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('tom-contact-editor-fn')),
      'Dora Explorer',
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('tom-contact-editor-save')),
    );
    await tester.tap(find.byKey(const Key('tom-contact-editor-save')));
    await _settle(tester);
    final dora = _contactsIn(
      app,
      _contactsDoc,
      _people,
    ).singleWhere((c) => c.displayName == 'Dora Explorer');
    expect(app.contactsArea.selection.uid, dora.uid);

    await tester.tap(find.byKey(const Key('tom-contact-view-delete')));
    await _settle(tester);
    expect(find.text('Delete Dora Explorer?'), findsOneWidget);
    await tester.tap(find.byKey(WebworkContactsSectionBody.deleteConfirmKey));
    await _settle(tester);
    expect(_contactsIn(app, _contactsDoc, _people).map((c) => c.uid), [
      _ada.uid,
      _bob.uid,
    ]);
  });

  testWidgets('K5: import shows the review and applies; export goes through '
      'Save as [1227]', (tester) async {
    final app = await _app(tester);
    final actions = _Actions();
    app.actions = actions;
    app.areaLayout.selectArea(WebworkContactsIds.area);
    await _pump(tester, app, WebworkContactsAreaPanel(app: app));
    await tester.tap(find.byKey(const Key('tom-contact-list-import')));
    await _settle(tester);
    final vcf = VCardCodec().encode([
      _ada.copyWith(title: const ContactValue('Countess')),
      _cara,
    ]);
    await tester.enterText(
      find.byKey(WebworkContactsSectionBody.pasteFieldKey),
      vcf,
    );
    await tester.tap(find.byKey(WebworkContactsSectionBody.pasteImportKey));
    await _settle(tester);
    expect(find.text('1 new contact'), findsOneWidget);
    expect(find.text('1 contact updated'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-vcf-import-apply')));
    await _settle(tester);
    expect(_contactsIn(app, _contactsDoc, _people).map((c) => c.uid), [
      _ada.uid,
      _bob.uid,
      _cara.uid,
    ]);
    expect(
      find.text('Contacts imported: 1 added, 1 updated, 0 not readable.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('tom-contact-list-export')));
    await _settle(tester);
    final file = actions.saved.single;
    expect(file.name, 'People.vcf');
    expect(file.mimeType, 'text/vcard');
    expect(
      VCardCodec().decode(utf8.decode(file.bytes)).contacts.map((c) => c.uid),
      [_ada.uid, _bob.uid, _cara.uid],
    );
  });

  testWidgets('K6: Links lists the items naming the contact; Link to contact '
      'writes the reference; an item\'s Links tab resolves it [1227]', (
    tester,
  ) async {
    final app = await _app(tester);
    final source = webworkContactsSources(app).first;
    final mentions = webworkContactMentions(app, source, _ada);
    expect(
      [for (final m in mentions) '${m.item.itemId}:${m.kind.name}'],
      ['review:person', 'mail:unlinked'],
    );
    app.contactsArea.show(source.key, uid: _ada.uid);
    await _pump(tester, app, WebworkContactLinksPanel(app: app));
    expect(find.text('Review the plan'), findsOneWidget);
    await tester.tap(
      find.byKey(WebworkContactLinksPanel.linkKey(_project, 'mail')),
    );
    await tester.pump();
    final mail = app.workspace.documents[_project]!.item('mail')!;
    expect(mail.assignees.single.contact, '../contacts.webwork#urn:uuid:ada');
    expect(mail.assignees.single.name, 'Ada Lovelace');
    expect(
      webworkContactMentions(app, source, _ada).map((m) => m.kind),
      everyElement(WebworkMentionKind.person),
    );
    expect(
      webworkResolveContact(
        app,
        mail.assignees.single.contact!,
        itemLocator: _project,
      )?.contact.uid,
      _ada.uid,
    );
    expect(
      webworkResolveContact(app, '#urn:uuid:nobody', itemLocator: _project),
      isNull,
    );
  });

  testWidgets('K7: offers carry the reference relative to the item; Add to '
      'contacts copies a contact of another document [1227]', (tester) async {
    final app = await _app(tester);
    final offers = webworkContactOffers(app, itemLocator: _project);
    expect(
      [for (final o in offers) '${o.name}|${o.address}|${o.contact}'],
      [
        'Ada Lovelace|ada@example.org|../contacts.webwork#urn:uuid:ada',
        'Bob Builder|555-0100|../contacts.webwork#urn:uuid:bob',
        'Cara Pilot|cara@apollo.example|#urn:uuid:cara',
      ],
    );
    await _pump(tester, app, WebworkContactsPanel(app: app));
    final add = find.byKey(
      WebworkContactsPanel.addKey('$_project#$_team', _cara.uid),
    );
    expect(add, findsOneWidget);
    await tester.tap(add);
    await tester.pump();
    expect(
      _contactsIn(app, _contactsDoc, _people).map((c) => c.uid),
      contains(_cara.uid),
    );
    expect(add, findsNothing, reason: 'held now');
  });

  testWidgets('K8: read-only shows no editing; graded none, Delete and Add to '
      'contacts are not offered; the area is registered [1227]', (
    tester,
  ) async {
    final app = await _app(tester);
    expect(
      app.areaLayout.areas.map((a) => a.id),
      contains(WebworkContactsIds.area),
    );
    app.setReadOnly(_contactsDoc, true);
    app.areaLayout.selectArea(WebworkContactsIds.area);
    app.contactsArea.show('$_contactsDoc#$_people', uid: _ada.uid);
    await _pump(tester, app, WebworkContactsAreaPanel(app: app));
    expect(find.byKey(const Key('tom-contact-view-name')), findsOneWidget);
    expect(find.byKey(const Key('tom-contact-view-edit')), findsNothing);
    expect(find.byKey(const Key('tom-contact-list-new')), findsNothing);
    expect(find.byKey(const Key('tom-contact-list-import')), findsNothing);
    app.setReadOnly(_contactsDoc, false);

    await withAuthGrades(
      {
        'tom_webwork_ui.actions.deleteContactAction': TomAuthState.none,
        'tom_webwork_ui.actions.addToContactsAction': TomAuthState.none,
      },
      () async {
        await _pump(tester, app, WebworkContactsAreaPanel(app: app));
        expect(find.byKey(const Key('tom-contact-view-edit')), findsOneWidget);
        expect(find.byKey(const Key('tom-contact-view-delete')), findsNothing);
        await _pump(tester, app, WebworkContactsPanel(app: app));
        expect(
          find.byKey(
            WebworkContactsPanel.addKey('$_project#$_team', _cara.uid),
          ),
          findsNothing,
        );
      },
    );
  });

  testWidgets('K9: Links lists a todo file\'s items naming the contact and '
      'holding its address; Link to contact writes the reference relative '
      'to the file, one edit of it; a mention opens in Todos [1227]', (
    tester,
  ) async {
    final app = await _app(tester);
    const file = 'mem:/w/team/tasks.todo.yaml';
    final text = TomMemoryTodoFileText('''# The team's todos.
todos:
  - id: tt1_aa-agenda
    title: Send the agenda
    status: not-started
    assignees:
      - address: ada@example.org
        name: Ada
        contact: "../contacts.webwork#urn:uuid:ada"
  - id: tt2_aa-slides
    title: Check the slides   # by hand
    status: not-started
    assignees:
      - address: ada@example.org
  - id: tt3_aa-other
    title: Water the plants
    status: not-started
''');
    app.todoFileStores.set(file, TomTodoFileStore(storeId: file, text: text));
    await _pump(tester, app, const SizedBox());
    final source = webworkContactsSources(app).first;
    final mentions = webworkContactMentions(app, source, _ada);
    expect(
      [
        for (final m in mentions)
          if (m.todoFile != null) '${m.item.itemId}:${m.kind.name}',
      ],
      ['tt1_aa-agenda:person', 'tt2_aa-slides:unlinked'],
    );

    app.contactsArea.show(source.key, uid: _ada.uid);
    await _pump(tester, app, WebworkContactLinksPanel(app: app));
    expect(find.text('Send the agenda'), findsOneWidget);
    expect(find.text('Water the plants'), findsNothing);
    expect(find.textContaining('tasks.todo.yaml'), findsWidgets);
    await tester.tap(
      find.byKey(WebworkContactLinksPanel.linkKey(file, 'tt2_aa-slides')),
    );
    await _settle(tester);
    expect(text.text, contains('contact: "../contacts.webwork#urn:uuid:ada"'));
    expect(
      RegExp('../contacts.webwork#urn:uuid:ada').allMatches(text.text).length,
      2,
      reason: 'the one held already and the one written',
    );
    expect(
      text.text,
      contains('# by hand'),
      reason: 'the rest kept as written',
    );
    expect(text.text, contains('name: Ada Lovelace'));
    expect(
      webworkContactMentions(
        app,
        source,
        _ada,
      ).where((m) => m.todoFile != null).map((m) => m.kind),
      everyElement(WebworkMentionKind.person),
    );

    await tester.tap(find.text('Send the agenda'));
    await tester.pump();
    expect(app.areaLayout.activeArea.id, WebworkTodosIds.area);
    expect(app.todos.listKey, 'file:$file');
    expect(app.todos.selectedId, 'tt1_aa-agenda');
  });
}
