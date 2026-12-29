/// The Contacts area (D4 §2.1, D41 §7): a shortcut to the contacts document,
/// and the other contacts sections of the open documents.
///
/// - **Left panel.** *Contacts*: the contacts document's contacts, then each
///   other contacts section's under its heading (a team's, a project's), a
///   contact of another document with **Add to contacts**; the contacts
///   document's first-use or missing notice. *Groups*: the `CATEGORIES`
///   values of the section shown, with their counts. *Search*: over names,
///   organisation, email, phone and notes of every section. *Links*: the
///   items that name the contact shown — through a people field, a
///   `related` entry or a link in their text — and those that hold one of
///   its addresses without a reference, with **Link to contact**.
/// - **Middle panel.** The section shown, drawn with its frame
///   ([WebworkHostedSection]): the contact list beside a contact, its view
///   or its editor, with import and export. The left tabs choose what it
///   shows through the area's [WebworkContactsSelection].
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart'
    show tomContactGroups, tomContactMatches;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeEditor, ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../area_documents/area_documents.dart' show WebworkAreaDocumentGate;
import '../../contacts/contacts_state.dart';
import '../../content/attachment.dart' show webworkUiScope;
import '../../items/item_views.dart' show webworkOpenInCurrentArea;
import '../../shell/app_state.dart';
import '../hosted_section.dart';
import '../todos/todos_area.dart'
    show WebworkTodosIds, webworkTodoItemWritable, webworkTodoListKeyOf;
import '../section_areas.dart' show webworkAreaShown, webworkDocumentLabel;

/// The ids of the Contacts area and its left tabs.
abstract final class WebworkContactsIds {
  static const area = webworkContactsAreaId;
  static const contactsTab = 'contacts-contacts';
  static const groupsTab = 'contacts-groups';
  static const searchTab = 'contacts-search';
  static const linksTab = 'contacts-links';
}

/// The Contacts area's state: the section shown and what it shows.
class WebworkContactsAreaState extends ChangeNotifier {
  String? _sourceKey;

  /// The contact, group and search words of the section shown.
  final WebworkContactsSelection selection = WebworkContactsSelection();

  /// Where the section shown publishes its editor (undo, redo).
  final ValueNotifier<ForgeEditor?> editor = ValueNotifier(null);

  /// The section chosen, `<locator>#<section>`; null: the first.
  String? get sourceKey => _sourceKey;

  /// Shows the section [key]; [uid] its contact (null: its list).
  void show(String key, {String? uid}) {
    if (key != _sourceKey) {
      _sourceKey = key;
      selection.showGroup(null);
      notifyListeners();
    }
    selection.select(uid);
  }

  @override
  void dispose() {
    selection.dispose();
    editor.dispose();
    super.dispose();
  }
}

/// The section the area shows: the one chosen while it is open, else the
/// first (the contacts document's); null when no open document has one.
WebworkContactsSource? webworkShownContactsSource(WebworkAppState app) {
  final sources = webworkContactsSources(app);
  if (sources.isEmpty) return null;
  final key = app.contactsArea.sourceKey;
  for (final source in sources) {
    if (source.key == key) return source;
  }
  return sources.first;
}

/// The contact the area shows, with its section; null when none.
WebworkFoundContact? webworkShownContact(WebworkAppState app) {
  final source = webworkShownContactsSource(app);
  final uid = app.contactsArea.selection.uid;
  if (source == null || uid == null) return null;
  for (final contact in webworkContactsOf(
    webworkContactsSectionOf(app, source)!,
  )) {
    if (contact.uid == uid) return WebworkFoundContact(source, contact);
  }
  return null;
}

/// Opens the Contacts area on the contact a reference [ref], stored by an
/// item at [itemLocator], names; answers false when it does not resolve.
bool webworkShowContact(
  WebworkAppState app,
  String ref, {
  required String itemLocator,
}) {
  final found = webworkResolveContact(app, ref, itemLocator: itemLocator);
  if (found == null) return false;
  app.areaLayout.selectArea(WebworkContactsIds.area);
  app.contactsArea.show(found.source.key, uid: found.contact.uid);
  return true;
}

/// The contacts section of the contacts document that **Add to contacts**
/// writes into: the first, when the document is open and writable.
WebworkSection? webworkHomeContactsSection(WebworkAppState app) {
  for (final source in webworkContactsSources(app)) {
    if (source.ofContactsDocument && !app.isReadOnly(source.locator)) {
      return webworkContactsSectionOf(app, source);
    }
  }
  return null;
}

/// **Add to contacts** (D41 §6): copies [contact] into the contacts
/// document, as one undoable step; false when it has no writable contacts
/// section or holds the contact already.
bool webworkAddToContacts(WebworkAppState app, Contact contact) {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('actions.addToContactsAction').isInteractive) {
    return false;
  }
  final home = webworkHomeContactsSection(app);
  if (home == null) return false;
  if (webworkContactsOf(home).any((c) => c.uid == contact.uid)) return false;
  return webworkPutContact(home, contact) != null;
}

/// The Contacts area: its left tabs and its middle panel.
TomAreaRegistration webworkContactsArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkContactsIds.area,
    title: () => textScope.text('areas.contactsView.title'),
    icon: Icons.contacts_outlined,
    grade: () => textScope.auth('areas.contactsView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkContactsIds.contactsTab,
        title: () => textScope.text('areas.contacts.contactsTab.text'),
        icon: Icons.person_outline,
        grade: () => textScope.auth('areas.contacts.contactsTab'),
        builder: (_) => WebworkContactsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkContactsIds.groupsTab,
        title: () => textScope.text('areas.contacts.groupsTab.text'),
        icon: Icons.folder_outlined,
        grade: () => textScope.auth('areas.contacts.groupsTab'),
        builder: (_) => WebworkContactGroupsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkContactsIds.searchTab,
        title: () => textScope.text('areas.contacts.searchTab.text'),
        icon: Icons.search,
        grade: () => textScope.auth('areas.contacts.searchTab'),
        builder: (_) => WebworkContactSearchPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkContactsIds.linksTab,
        title: () => textScope.text('areas.contacts.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.contacts.linksTab'),
        builder: (_) => WebworkContactLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(
      editor: app.contactsArea.editor,
      builder: (_) => WebworkContactsAreaPanel(app: app),
    ),
  );
}

Listenable _watch(WebworkAppState app) => Listenable.merge([
  app,
  app.workspace,
  app.contactsArea,
  app.contactsArea.selection,
  app.areaDocuments,
]);

/// The Contacts tab: the contacts document's first-use or missing notice,
/// then every contacts section with its contacts.
class WebworkContactsPanel extends StatelessWidget {
  const WebworkContactsPanel({super.key, required this.app});

  final WebworkAppState app;

  static ValueKey<String> sourceKey(String key) =>
      ValueKey('webwork-contacts-source-$key');
  @visibleForTesting
  static ValueKey<String> contactKey(String source, String uid) =>
      ValueKey('webwork-contacts-contact-$source-$uid');
  static ValueKey<String> addKey(String source, String uid) =>
      ValueKey('webwork-contacts-add-$source-$uid');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _watch(app),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final theme = Theme.of(context);
      final shown = webworkShownContactsSource(app);
      final selected = app.contactsArea.selection.uid;
      final home = webworkHomeContactsSection(app);
      final homeUids = {
        if (home != null)
          for (final c in webworkContactsOf(home)) c.uid,
      };
      final canAdd =
          home != null &&
          textScope.auth('actions.addToContactsAction').isVisible;
      final sources = webworkContactsSources(app);
      return ListView(
        children: [
          // The contacts document: its first-use or missing notice.
          WebworkAreaDocumentGate(
            kind: WebworkAreaDocumentKind.contacts,
            builder: (_, _) => const SizedBox.shrink(),
          ),
          for (final source in sources) ...[
            ListTile(
              key: sourceKey(source.key),
              dense: true,
              selected: source == shown && selected == null,
              title: Text(source.label, style: theme.textTheme.labelLarge),
              subtitle: source.ofContactsDocument
                  ? null
                  : Text(webworkDocumentLabel(app, source.locator)),
              onTap: () => app.contactsArea.show(source.key),
            ),
            for (final contact in [
              ...webworkContactsOf(webworkContactsSectionOf(app, source)!),
            ]..sort((a, b) => a.displayName.compareTo(b.displayName)))
              ListTile(
                key: contactKey(source.key, contact.uid),
                dense: true,
                contentPadding: const EdgeInsetsDirectional.only(
                  start: 28,
                  end: 8,
                ),
                selected: source == shown && contact.uid == selected,
                title: Text(contact.displayName),
                onTap: () =>
                    app.contactsArea.show(source.key, uid: contact.uid),
                trailing:
                    canAdd &&
                        !source.ofContactsDocument &&
                        !homeUids.contains(contact.uid)
                    ? IconButton(
                        key: addKey(source.key, contact.uid),
                        tooltip: textScope.text(
                          'actions.addToContactsAction.label',
                        ),
                        icon: const Icon(Icons.person_add_alt, size: 18),
                        onPressed:
                            textScope
                                .auth('actions.addToContactsAction')
                                .isInteractive
                            ? () => webworkAddToContacts(app, contact)
                            : null,
                      )
                    : null,
              ),
          ],
        ],
      );
    },
  );
}

/// The Groups tab: the `CATEGORIES` values of the section shown, with their
/// counts; choosing one filters its list.
class WebworkContactGroupsPanel extends StatelessWidget {
  const WebworkContactGroupsPanel({super.key, required this.app});

  final WebworkAppState app;

  static const allKey = ValueKey('webwork-contacts-group-all');
  static ValueKey<String> groupKey(String group) =>
      ValueKey('webwork-contacts-group-$group');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _watch(app),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final source = webworkShownContactsSource(app);
      final selection = app.contactsArea.selection;
      final contacts = source == null
          ? const <Contact>[]
          : webworkContactsOf(webworkContactsSectionOf(app, source)!);
      final groups = tomContactGroups(contacts);
      return ListView(
        children: [
          ListTile(
            key: allKey,
            dense: true,
            selected: selection.group == null,
            title: Text(textScope.text('contacts.allGroupsText.label')),
            trailing: Text('${contacts.length}'),
            onTap: () {
              selection.showGroup(null);
              selection.select(null);
            },
          ),
          for (final MapEntry(key: group, value: count) in groups.entries)
            ListTile(
              key: groupKey(group),
              dense: true,
              selected: selection.group == group,
              leading: const Icon(Icons.folder_outlined, size: 18),
              title: Text(group),
              trailing: Text('$count'),
              onTap: () {
                selection.showGroup(group);
                selection.select(null);
              },
            ),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(textScope.text('contacts.noGroupsText.label')),
            ),
        ],
      );
    },
  );
}

/// The Search tab: a search over names, organisation, email, phone and
/// notes of every contacts section; the words also narrow the list shown.
class WebworkContactSearchPanel extends StatefulWidget {
  const WebworkContactSearchPanel({super.key, required this.app});

  final WebworkAppState app;

  static const fieldKey = Key('webwork-contacts-search-field');
  static ValueKey<String> resultKey(String source, String uid) =>
      ValueKey('webwork-contacts-result-$source-$uid');

  @override
  State<WebworkContactSearchPanel> createState() =>
      _WebworkContactSearchPanelState();
}

class _WebworkContactSearchPanelState extends State<WebworkContactSearchPanel> {
  late final TextEditingController _search = TextEditingController(
    text: widget.app.contactsArea.selection.query,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: _watch(app),
      builder: (context, _) {
        final textScope = ForgeTextScope(webworkUiScope());
        final query = app.contactsArea.selection.query;
        return ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextField(
                key: WebworkContactSearchPanel.fieldKey,
                controller: _search,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  hintText: textScope.text('contacts.searchField.label'),
                ),
                onChanged: (text) => app.contactsArea.selection.query = text,
              ),
            ),
            if (query.trim().isNotEmpty)
              for (final source in webworkContactsSources(app))
                for (final contact in webworkContactsOf(
                  webworkContactsSectionOf(app, source)!,
                ))
                  if (tomContactMatches(contact, query))
                    ListTile(
                      key: WebworkContactSearchPanel.resultKey(
                        source.key,
                        contact.uid,
                      ),
                      dense: true,
                      title: Text(contact.displayName),
                      subtitle: Text(source.label),
                      onTap: () =>
                          app.contactsArea.show(source.key, uid: contact.uid),
                    ),
          ],
        );
      },
    );
  }
}

/// The Links tab: the items that name the contact shown.
class WebworkContactLinksPanel extends StatelessWidget {
  const WebworkContactLinksPanel({super.key, required this.app});

  final WebworkAppState app;

  static const emptyKey = ValueKey('webwork-contacts-links-empty');
  static ValueKey<String> _mentionKey(String locator, String id) =>
      ValueKey('webwork-contacts-mention-$locator#$id');
  @visibleForTesting
  static ValueKey<String> linkKey(String locator, String id) =>
      ValueKey('webwork-contacts-link-$locator#$id');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _watch(app),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final theme = Theme.of(context);
      final found = webworkShownContact(app);
      if (found == null) {
        return Center(
          key: emptyKey,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              textScope.text('contacts.linksEmptyText.label'),
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      final mentions = webworkContactMentions(app, found.source, found.contact);
      final linkGrade = textScope.auth('actions.linkToContactAction');
      String kindText(WebworkMentionKind kind) => switch (kind) {
        WebworkMentionKind.person => textScope.text(
          'contacts.personMentionText.label',
        ),
        WebworkMentionKind.related => textScope.text(
          'contacts.relatedMentionText.label',
        ),
        WebworkMentionKind.inText => textScope.text(
          'contacts.inTextMentionText.label',
        ),
        WebworkMentionKind.unlinked => textScope.text(
          'contacts.unlinkedMentionText.label',
        ),
      };
      return ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              found.contact.displayName,
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (mentions.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(textScope.text('contacts.noLinksText.label')),
            ),
          for (final mention in mentions)
            ListTile(
              key: _mentionKey(mention.item.locator, mention.item.itemId),
              dense: true,
              title: Text(mention.label),
              subtitle: Text(
                [
                  kindText(mention.kind),
                  ?mention.address,
                  switch (mention.todoFile) {
                    final file? => file.split(RegExp(r'[/\\]')).last,
                    null => webworkDocumentLabel(app, mention.item.locator),
                  },
                ].join(' · '),
              ),
              onTap: () => webworkOpenContactMention(app, mention),
              trailing:
                  mention.kind == WebworkMentionKind.unlinked &&
                      linkGrade.isVisible &&
                      switch (mention.fileItem) {
                        final item? => webworkTodoItemWritable(app, item),
                        null => !app.isReadOnly(mention.item.locator),
                      }
                  ? TextButton(
                      key: linkKey(mention.item.locator, mention.item.itemId),
                      onPressed: linkGrade.isInteractive
                          ? () => webworkLinkToContact(
                              app,
                              mention,
                              found.source,
                              found.contact,
                            )
                          : null,
                      child: Text(
                        textScope.text('actions.linkToContactAction.label'),
                      ),
                    )
                  : null,
            ),
        ],
      );
    },
  );
}

/// Opens [mention]'s item: a document's in the current area's middle panel,
/// a todo file's where the Todos area opens it — its file's list, the item
/// selected.
void webworkOpenContactMention(
  WebworkAppState app,
  WebworkContactMention mention,
) {
  final item = mention.fileItem;
  if (item == null) {
    webworkOpenInCurrentArea(app, mention.item);
    return;
  }
  app.areaLayout.selectArea(WebworkTodosIds.area);
  app.todos
    ..showList(webworkTodoListKeyOf(item))
    ..select(item.entry.id);
}

/// The middle panel: the section shown with its frame, driven by the area's
/// selection; the contacts document's notice when no section is open.
class WebworkContactsAreaPanel extends StatelessWidget {
  const WebworkContactsAreaPanel({super.key, required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.workspace,
      app.contactsArea,
      app.areaDocuments,
      app.areaLayout,
    ]),
    builder: (context, _) {
      if (!webworkAreaShown(app, WebworkContactsIds.area)) {
        return const SizedBox.shrink();
      }
      final source = webworkShownContactsSource(app);
      if (source == null) {
        final textScope = ForgeTextScope(webworkUiScope());
        return WebworkAreaDocumentGate(
          kind: WebworkAreaDocumentKind.contacts,
          builder: (_, _) => Center(
            child: Text(textScope.text('contacts.noSectionText.label')),
          ),
        );
      }
      return WebworkContactsSelectionScope(
        selection: app.contactsArea.selection,
        child: WebworkHostedSection(
          app: app,
          locator: source.locator,
          sectionId: source.sectionId,
          editor: app.contactsArea.editor,
        ),
      );
    },
  );
}
