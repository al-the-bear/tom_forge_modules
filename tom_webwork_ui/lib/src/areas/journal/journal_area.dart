/// The Journal area (D8 §11.4, D4 §2.1, D1 §7.9): a view on the user's
/// personal journal document (07_woneb3's area document) and the journal
/// sections of the other loaded documents.
///
/// - **Left panel.** The journals of the personal journal document, then
///   those of the other loaded documents (a team's journal); *New journal*
///   makes a `journal` section in the personal journal document; a
///   journal's menu deletes it, and with it every membership naming it (its
///   entries stay in their lists).
/// - **Middle panel.** `tom_todo_ui`'s journal view of the chosen journal:
///   its entries (items whose memberships name it, and the `members` of its
///   body — todo files' todos, which hold no memberships), by day in the
///   journal's sort order, each with the other journals it is in. Quick add
///   writes an entry into the journal document's home list "Journal
///   entries", created with the first entry; the entry editor edits its
///   title, its text (a plain Markdown field) and its date. *Move to todo*
///   is one way; a migrated entry offers *Remove from journal*, *Open as
///   todo* (the todo editor) and *Open in Todo View*; *Edit as todo* opens
///   the generic item view. An entry of a document that is not loaded is
///   shown as such, with Open.
///
/// Every write is one undo step in the item's home store.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:uuid/uuid.dart';

import '../../area_documents/area_documents.dart' show WebworkAreaDocumentGate;
import '../../content/attachment.dart' show webworkUiScope;
import '../../items/item_views.dart';
import '../../items/links_panel.dart';
import '../../shell/app_state.dart';
import '../../texts/package_scope.dart';
import '../gathering.dart';
import '../todos/todos_area.dart'
    show
        WebworkTodosIds,
        webworkTodoItemWritable,
        webworkTodoListKeyOf,
        webworkWriteTodoItem;

/// The ids of the Journal area and its left tabs.
abstract final class WebworkJournalIds {
  static const area = 'journal';
  static const journalsTab = 'journal-journals';
  static const linksTab = 'journal-links';
}

/// A journal: a `journal` section of an open document.
@immutable
class WebworkJournalRef {
  const WebworkJournalRef(this.locator, this.sectionId);

  final String locator;
  final String sectionId;

  String get key => '$locator#$sectionId';

  @override
  bool operator ==(Object other) =>
      other is WebworkJournalRef && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The Journal area's chosen journal.
class WebworkJournalState extends ChangeNotifier {
  WebworkJournalRef? _selected;

  WebworkJournalRef? get selected => _selected;

  void select(WebworkJournalRef? ref) {
    if (ref == _selected) return;
    _selected = ref;
    notifyListeners();
  }
}

/// The journals: the personal journal document's first, then the journal
/// sections of the other open documents, each in document order.
List<WebworkJournalRef> webworkJournals(WebworkAppState app) {
  final personal = app.areaDocuments.locatorOf(
    WebworkAreaDocumentKind.personalJournal,
  );
  List<WebworkJournalRef> of(String locator) => [
    for (final section
        in app.workspace.documents[locator]?.sections.values ??
            const <WebworkSection>[])
      if (section.type == WebworkBodyKind.journal)
        WebworkJournalRef(locator, section.id),
  ];
  return [
    if (personal != null) ...of(personal),
    for (final locator in app.workspace.documents.keys)
      if (locator != personal) ...of(locator),
  ];
}

/// [ref]'s section, or null when its document is not open.
WebworkSection? webworkJournalSection(
  WebworkAppState app,
  WebworkJournalRef ref,
) => app.workspace.documents[ref.locator]?.sections[ref.sectionId];

/// Whether [ref]'s personal: it is in the personal journal document.
bool webworkIsPersonalJournal(WebworkAppState app, WebworkJournalRef ref) =>
    app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal) ==
    ref.locator;

/// The icon a journal's `icon` names.
IconData webworkJournalIcon(WebworkSection section) =>
    switch (section.content['icon']) {
      'star' => Icons.star_outline,
      'work' => Icons.work_outline,
      'travel' || 'plane' => Icons.flight_outlined,
      'heart' => Icons.favorite_outline,
      'idea' || 'bulb' => Icons.lightbulb_outline,
      'team' || 'people' => Icons.groups_outlined,
      _ => Icons.menu_book_outlined,
    };

/// One entry of a journal: where it lives and its date there.
class WebworkJournalEntry {
  const WebworkJournalEntry({
    required this.item,
    required this.date,
    this.member = false,
  });

  final WebworkGatheredItem item;
  final DateTime? date;

  /// Listed in the journal body's `members` (a todo file's todo), not by a
  /// membership on the item.
  final bool member;

  String get key => item.todoFile != null
      ? 'file:${item.todoFile}#${item.entry.id}'
      : 'doc:${item.locator}#${item.entry.id}';
}

/// The predicate naming [ref] from [item]'s home.
TomJournalNames webworkJournalNamesFor(
  WebworkJournalRef ref,
  WebworkGatheredItem item,
) => tomJournalNames(
  ref.sectionId,
  journalLocator: ref.locator,
  hostLocator: item.locator,
);

/// [ref]'s entries among what the area gathers, in the journal's sort
/// order.
List<WebworkJournalEntry> webworkJournalRows(
  WebworkAppState app,
  WebworkJournalRef ref,
) {
  final section = webworkJournalSection(app, ref);
  if (section == null) return const [];
  final gathered = webworkGather(app, WebworkJournalIds.area).items;
  final entries = <WebworkJournalEntry>[
    for (final item in gathered)
      if (tomEntryDate(item.entry.payload, webworkJournalNamesFor(ref, item))
          case final date
          when tomInJournal(
            item.entry.payload,
            webworkJournalNamesFor(ref, item),
          ))
        WebworkJournalEntry(item: item, date: date),
  ];
  // D1 §7.9: the members a todo file's todos are recorded as.
  for (final raw in (section.content['members'] as List?) ?? const []) {
    if (raw is! Map) continue;
    final memberRef = '${raw[r'$ref'] ?? ''}';
    final id = memberRef.split('/').last;
    for (final item in gathered) {
      if (item.todoFile != null && item.entry.id == id) {
        entries.add(
          WebworkJournalEntry(
            item: item,
            date: tomParseMoment(raw['order']?.toString()),
            member: true,
          ),
        );
      }
    }
  }
  final newestFirst = section.content['sort'] != 'oldest-first';
  entries.sort((a, b) {
    final x = a.date;
    final y = b.date;
    if (x == null || y == null) {
      if (x != null) return -1;
      if (y != null) return 1;
      return a.item.entry.payload.headline.compareTo(
        b.item.entry.payload.headline,
      );
    }
    return newestFirst ? y.compareTo(x) : x.compareTo(y);
  });
  return entries;
}

/// The names of the other journals [entry] is in.
List<String> webworkOtherJournals(
  WebworkAppState app,
  WebworkJournalRef ref,
  WebworkJournalEntry entry,
) {
  final item = entry.item;
  final names = webworkJournalNamesFor(ref, item);
  return [
    for (final m in item.entry.payload.memberships)
      if (!names(m.ref))
        if (_journalNamed(app, m.ref, item.locator) case final section?)
          section.headline,
  ];
}

WebworkSection? _journalNamed(
  WebworkAppState app,
  String ref,
  String? hostLocator,
) {
  final hash = ref.lastIndexOf('#');
  if (hash < 0) return null;
  final locator = hash == 0 ? hostLocator : ref.substring(0, hash);
  final section =
      app.workspace.documents[locator]?.sections[ref.substring(hash + 1)];
  return section?.type == WebworkBodyKind.journal ? section : null;
}

/// The id of the home list "Journal entries" of [document], made (one step
/// of the running group) when there is none.
String webworkJournalHomeList(WebworkDocument document) {
  final textScope = ForgeTextScope(webworkUiScope());
  final headline = textScope.text('journal.entriesListNameText.label');
  for (final section in document.sections.values) {
    if (section.type == WebworkBodyKind.list && section.headline == headline) {
      return section.id;
    }
  }
  final id = const Uuid().v4();
  document.createSection(
    id: id,
    type: WebworkBodyKind.list,
    headline: headline,
    parentId: document.rootId,
  );
  return id;
}

/// Writes a new entry [title] / [text] into [ref]'s journal at [at]: an
/// item of the journal document's home list, filed in the journal — one
/// undo step. Answers its id, or null when the document is not writable.
String? webworkAddJournalEntry(
  WebworkAppState app,
  WebworkJournalRef ref, {
  required String title,
  String? text,
  required DateTime at,
}) {
  final document = app.workspace.documents[ref.locator];
  if (document == null || app.isReadOnly(ref.locator)) return null;
  return document.runGroup(
    const ForgeText.id('journal.quickAddText.label'),
    () {
      final list = webworkJournalHomeList(document);
      final id = document.createItem(list, headline: title);
      document.updateItem(id, (item) {
        final entry = tomNewJournalEntry(
          id: id,
          headline: title,
          description: text,
          journalRef: '#${ref.sectionId}',
          at: at,
        );
        item
          ..itemTypes = entry.itemTypes
          ..status = entry.status
          ..description = entry.description
          ..memberships = entry.memberships;
      });
      return id;
    },
  );
}

/// Makes a new journal in the personal journal document; answers it, or
/// null when that document is not open and writable.
WebworkJournalRef? webworkNewJournal(WebworkAppState app) {
  final locator = app.areaDocuments.locatorOf(
    WebworkAreaDocumentKind.personalJournal,
  );
  final document = locator == null ? null : app.workspace.documents[locator];
  if (document == null || app.isReadOnly(locator!)) return null;
  final textScope = ForgeTextScope(webworkUiScope());
  final id = const Uuid().v4();
  document.createSection(
    id: id,
    type: WebworkBodyKind.journal,
    headline: textScope.text('journal.newJournalNameText.label'),
    parentId: document.rootId,
    label: const ForgeText.id('journal.newJournalText.label'),
  );
  return WebworkJournalRef(locator, id);
}

/// Deletes the journal [ref]: its section goes, and every membership naming
/// it on the open documents' items (one undo step per document); the
/// entries stay in their lists.
void webworkDeleteJournal(WebworkAppState app, WebworkJournalRef ref) {
  final journalDocument = app.workspace.documents[ref.locator];
  if (journalDocument == null || app.isReadOnly(ref.locator)) return;
  const label = ForgeText.id('journal.deleteJournalText.label');
  for (final MapEntry(key: locator, value: document)
      in app.workspace.documents.entries) {
    if (app.isReadOnly(locator)) continue;
    final names = tomJournalNames(
      ref.sectionId,
      journalLocator: ref.locator,
      hostLocator: locator,
    );
    final named = [
      for (final id in document.itemIds)
        if (document.item(id) case final item?
            when id != ref.sectionId && tomInJournal(item, names))
          id,
    ];
    if (named.isEmpty && locator != ref.locator) continue;
    document.runGroup(label, () {
      for (final id in named) {
        document.updateItem(
          id,
          (item) => tomRemoveFromJournal(item, names),
          label: label,
        );
      }
      if (locator == ref.locator) {
        document.deleteSection(ref.sectionId, label: label);
      }
    });
  }
  if (app.journal.selected == ref) app.journal.select(null);
}

/// The Journal area: its left tabs and its middle panel.
TomAreaRegistration webworkJournalArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkJournalIds.area,
    title: () => textScope.text('areas.journalView.title'),
    icon: Icons.menu_book_outlined,
    grade: () => textScope.auth('areas.journalView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkJournalIds.journalsTab,
        title: () => textScope.text('areas.journal.journalsTab.text'),
        icon: Icons.book_outlined,
        grade: () => textScope.auth('areas.journal.journalsTab'),
        builder: (_) => WebworkJournalsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkJournalIds.linksTab,
        title: () => textScope.text('areas.journal.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.journal.linksTab'),
        builder: (_) => WebworkLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(builder: (_) => WebworkJournalPanel(app: app)),
  );
}

/// The Journals tab: the personal journals, the other journals, *New
/// journal*; each journal's menu deletes it.
class WebworkJournalsPanel extends StatelessWidget {
  const WebworkJournalsPanel({super.key, required this.app});

  final WebworkAppState app;

  @visibleForTesting
  static ValueKey<String> journalKey(WebworkJournalRef ref) =>
      ValueKey('webwork-journal-${ref.key}');
  static ValueKey<String> menuKey(WebworkJournalRef ref) =>
      ValueKey('webwork-journal-menu-${ref.key}');
  @visibleForTesting
  static const newJournalKey = Key('webwork-journal-new');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.journal,
      app.workspace,
      app.areaDocuments,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final theme = Theme.of(context);
      final journals = webworkJournals(app);
      final personal = [
        for (final ref in journals)
          if (webworkIsPersonalJournal(app, ref)) ref,
      ];
      final others = [
        for (final ref in journals)
          if (!webworkIsPersonalJournal(app, ref)) ref,
      ];
      final newGrade = textScope.auth('journal.newJournalButton');
      final menuGrade = textScope.auth('journal.journalOptionsIconButton');
      Widget tile(WebworkJournalRef ref) {
        final section = webworkJournalSection(app, ref)!;
        final writable = !app.isReadOnly(ref.locator);
        return ListTile(
          key: journalKey(ref),
          dense: true,
          selected: app.journal.selected == ref,
          leading: Icon(webworkJournalIcon(section), size: 18),
          title: Text(section.headline),
          onTap: () => app.journal.select(ref),
          trailing: writable && menuGrade.isVisible
              ? PopupMenuButton<String>(
                  key: menuKey(ref),
                  enabled: menuGrade.isInteractive,
                  tooltip: textScope.text(
                    'journal.journalOptionsIconButton.tooltip',
                  ),
                  icon: const Icon(Icons.more_vert, size: 18),
                  onSelected: (_) {
                    if (!textScope
                        .auth('journal.journalOptionsIconButton')
                        .isInteractive) {
                      return;
                    }
                    webworkDeleteJournal(app, ref);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      key: ValueKey('webwork-journal-delete-${ref.key}'),
                      value: 'delete',
                      child: Text(
                        textScope.text('journal.deleteJournalMenuItem.label'),
                      ),
                    ),
                  ],
                )
              : null,
        );
      }

      return ListView(
        children: [
          // The personal journal document: its first-use or missing notice.
          WebworkAreaDocumentGate(
            kind: WebworkAreaDocumentKind.personalJournal,
            builder: (_, _) => const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Text(
              textScope.text('journal.personalHeadingText.label'),
              style: theme.textTheme.labelLarge,
            ),
          ),
          for (final ref in personal) tile(ref),
          if (newGrade.isVisible)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: newJournalKey,
                icon: const Icon(Icons.add, size: 18),
                label: Text(textScope.text('journal.newJournalButton.label')),
                onPressed:
                    newGrade.isInteractive &&
                        app.areaDocuments.locatorOf(
                              WebworkAreaDocumentKind.personalJournal,
                            ) !=
                            null
                    ? () {
                        if (!textScope
                            .auth('journal.newJournalButton')
                            .isInteractive) {
                          return;
                        }
                        final made = webworkNewJournal(app);
                        if (made != null) app.journal.select(made);
                      }
                    : null,
              ),
            ),
          if (others.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
              child: Text(
                textScope.text('journal.otherHeadingText.label'),
                style: theme.textTheme.labelLarge,
              ),
            ),
            for (final ref in others) tile(ref),
          ],
          if (journals.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                textScope.text('journal.noJournalsText.label'),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      );
    },
  );
}

/// The middle panel: the chosen journal (the first, when none is chosen).
class WebworkJournalPanel extends StatelessWidget {
  const WebworkJournalPanel({super.key, required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.journal,
      app.workspace,
      app.gathering,
      app.areaDocuments,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final journals = webworkJournals(app);
      final selected = app.journal.selected;
      final ref = selected != null && journals.contains(selected)
          ? selected
          : journals.firstOrNull;
      if (ref == null) {
        return Center(
          child: Text(textScope.text('journal.noJournalSelectedText.label')),
        );
      }
      final section = webworkJournalSection(app, ref)!;
      final entries = webworkJournalRows(app, ref);
      final byKey = {for (final e in entries) e.key: e};
      final writable = !app.isReadOnly(ref.locator);
      return webworkInPackageScope(
        'tom_todo_ui',
        () => TomJournalView(
          key: ValueKey('webwork-journal-view-${ref.key}'),
          title: section.headline,
          description: section.description,
          rows: [
            for (final entry in entries)
              TomJournalRow(
                key: entry.key,
                item: entry.item.entry.payload,
                date: entry.date,
                otherJournals: webworkOtherJournals(app, ref, entry),
                readOnly: !webworkTodoItemWritable(app, entry.item),
                notLoaded: entry.item.fromDeviceIndex,
              ),
          ],
          onQuickAdd: writable
              ? (title, text) => webworkAddJournalEntry(
                  app,
                  ref,
                  title: title,
                  text: text,
                  at: app.clock.now(),
                )
              : null,
          onOpen: (row) => unawaited(_open(context, ref, byKey[row.key]!)),
          onMoveToTodo: (row) => unawaited(
            webworkWriteTodoItem(
              app,
              byKey[row.key]!.item,
              tomMoveEntryToTodo,
              label: const ForgeText.id('journal.moveToTodoText.label'),
            ),
          ),
          onRemove: (row) => unawaited(_remove(ref, byKey[row.key]!)),
          onEditAsTodo: (row) {
            final item = byKey[row.key]!.item;
            if (item.locator == null) return;
            unawaited(
              webworkShowAllFields(
                context,
                app,
                WebworkItemRef(locator: item.locator!, itemId: item.entry.id),
              ),
            );
          },
          onOpenAsTodo: (row) =>
              unawaited(_openAsTodo(context, byKey[row.key]!.item)),
          onOpenInTodoView: (row) => _openInTodos(byKey[row.key]!.item),
          onOpenDocument: (row) => unawaited(
            webworkOpenGatheredItem(context, app, byKey[row.key]!.item),
          ),
        ),
      );
    },
  );

  Future<void> _open(
    BuildContext context,
    WebworkJournalRef ref,
    WebworkJournalEntry entry,
  ) async {
    final item = entry.item;
    final edit = await webworkInPackageScope(
      'tom_todo_ui',
      () => showTomJournalEntryEditor(
        context,
        item: item.entry.payload,
        date: entry.date ?? app.clock.now(),
        readOnly: !webworkTodoItemWritable(app, item),
      ),
    );
    if (edit == null) return;
    await webworkWriteTodoItem(app, item, (draft) {
      draft
        ..headline = edit.headline
        ..description = edit.text;
      if (!entry.member) {
        final names = webworkJournalNamesFor(ref, item);
        tomFileInJournal(
          draft,
          tomJournalRef(
            ref.sectionId,
            journalLocator: ref.locator,
            hostLocator: item.locator,
          ),
          edit.date,
          names: names,
        );
      }
    }, label: const ForgeText.id('journal.editEntryText.label'));
    if (entry.member) _setMemberDate(ref, item.entry.id, edit.date);
  }

  /// A todo file's todo is filed in the journal body's `members`: its date
  /// is written there.
  void _setMemberDate(WebworkJournalRef ref, String id, DateTime date) {
    final document = app.workspace.documents[ref.locator];
    final section = document?.sections[ref.sectionId];
    if (document == null || section == null) return;
    final members = [
      for (final raw in (section.content['members'] as List?) ?? const [])
        if (raw is Map && '${raw[r'$ref']}'.split('/').last == id)
          {...raw, 'order': tomFormatMoment(date)}
        else
          raw,
    ];
    document.updateContent(section.id, {
      ...section.content,
      'members': members,
    }, label: const ForgeText.id('journal.editEntryText.label'));
  }

  Future<void> _remove(WebworkJournalRef ref, WebworkJournalEntry entry) async {
    if (entry.member) {
      final document = app.workspace.documents[ref.locator];
      final section = document?.sections[ref.sectionId];
      if (document == null || section == null || app.isReadOnly(ref.locator)) {
        return;
      }
      final members = [
        for (final raw in (section.content['members'] as List?) ?? const [])
          if (!(raw is Map &&
              '${raw[r'$ref']}'.split('/').last == entry.item.entry.id))
            raw,
      ];
      final body = {...section.content}..remove('members');
      if (members.isNotEmpty) body['members'] = members;
      document.updateContent(
        section.id,
        body,
        label: const ForgeText.id('journal.removeText.label'),
      );
      return;
    }
    await webworkWriteTodoItem(
      app,
      entry.item,
      (draft) =>
          tomRemoveFromJournal(draft, webworkJournalNamesFor(ref, entry.item)),
      label: const ForgeText.id('journal.removeText.label'),
    );
  }

  Future<void> _openAsTodo(
    BuildContext context,
    WebworkGatheredItem item,
  ) async {
    final edited = await webworkInPackageScope(
      'tom_todo_ui',
      () => showTomTodoDetails(
        context,
        todo: item.entry.payload,
        candidates: const [],
        author: app.authorId,
        readOnly: !webworkTodoItemWritable(app, item),
      ),
    );
    if (edited == null) return;
    await webworkWriteTodoItem(
      app,
      item,
      (draft) => tomCopyTodoDetails(edited, draft),
      label: const ForgeText.id('journal.todoDetailsText.label'),
    );
  }

  void _openInTodos(WebworkGatheredItem item) {
    app.areaLayout.selectArea(WebworkTodosIds.area);
    app.todos
      ..showList(webworkTodoListKeyOf(item))
      ..select(item.entry.id);
  }
}
