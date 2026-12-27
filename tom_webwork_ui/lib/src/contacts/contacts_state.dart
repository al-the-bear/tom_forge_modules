/// The contacts of the open documents (D41 §5, §7): where they are — the
/// contacts document's sections first, then the other documents' — what a
/// contacts section shows (the contact chosen, a group, the search words),
/// the people an item's fields are offered, the items that name a contact,
/// and writing a reference to one.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomPersonOffer;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../areas/gathering.dart' show WebworkGatheredItem, webworkGather;
import '../areas/todos/todos_area.dart' show webworkWriteTodoItem;
import '../items/item_views.dart' show WebworkItemRef;
import '../shell/app_state.dart';

/// The Contacts area's id (D41 §7), what it gathers todo files' items as.
const webworkContactsAreaId = 'contacts';

/// What a contacts section shows: the contact chosen (and whether it is
/// being edited, or a new one written), the group and the search words.
///
/// The Contacts area keeps one for the section it shows, so its left tabs
/// drive the middle panel; a section open in a Documents tab has its own.
class WebworkContactsSelection extends ChangeNotifier {
  String? _uid;
  String? _group;
  String _query = '';
  bool _editing = false;
  bool _creating = false;

  /// The contact shown; null: none.
  String? get uid => _uid;

  /// The group the list shows; null: every contact.
  String? get group => _group;
  String get query => _query;

  /// Whether the contact shown is being edited.
  bool get editing => _editing;

  /// Whether a new contact is being written.
  bool get creating => _creating;

  void select(String? uid) {
    _uid = uid;
    _editing = false;
    _creating = false;
    notifyListeners();
  }

  void showGroup(String? group) {
    _group = group;
    notifyListeners();
  }

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  void edit() {
    _editing = _uid != null;
    _creating = false;
    notifyListeners();
  }

  void create() {
    _creating = true;
    _editing = false;
    notifyListeners();
  }

  /// Ends editing; [uid] (a contact just written) is shown.
  void done([String? uid]) {
    _uid = uid ?? _uid;
    _editing = false;
    _creating = false;
    notifyListeners();
  }
}

/// Hands a [WebworkContactsSelection] to the contacts section below it.
class WebworkContactsSelectionScope
    extends InheritedNotifier<WebworkContactsSelection> {
  const WebworkContactsSelectionScope({
    super.key,
    required WebworkContactsSelection selection,
    required super.child,
  }) : super(notifier: selection);

  static WebworkContactsSelection? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<WebworkContactsSelectionScope>()
      ?.notifier;
}

/// One contacts section of an open document.
class WebworkContactsSource {
  const WebworkContactsSource({
    required this.locator,
    required this.sectionId,
    required this.label,
    required this.ofContactsDocument,
  });

  final String locator;
  final String sectionId;
  final String label;

  /// Whether it is a section of the user's contacts document.
  final bool ofContactsDocument;

  /// `<locator>#<section>`.
  String get key => '$locator#$sectionId';

  @override
  bool operator ==(Object other) =>
      other is WebworkContactsSource && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The contacts sections of the open documents: the contacts document's
/// first, then every other document's, in the order they were opened.
List<WebworkContactsSource> webworkContactsSources(WebworkAppState app) {
  final home = app.areaDocuments.locatorOf(WebworkAreaDocumentKind.contacts);
  final documents = app.workspace.documents;
  final locators = [
    if (home != null && documents.containsKey(home)) home,
    for (final locator in documents.keys)
      if (locator != home) locator,
  ];
  return [
    for (final locator in locators)
      for (final section in documents[locator]!.sections.values)
        if (section.type == WebworkBodyKind.contacts)
          WebworkContactsSource(
            locator: locator,
            sectionId: section.id,
            label: section.headline,
            ofContactsDocument: locator == home,
          ),
  ];
}

/// The section [source] names, or null when its document is not open.
WebworkSection? webworkContactsSectionOf(
  WebworkAppState app,
  WebworkContactsSource source,
) => app.workspace.documents[source.locator]?.sections[source.sectionId];

/// The address an item stores for [contact]: its preferred email, else its
/// first, else its preferred or first phone; null when it has neither.
String? webworkContactAddress(Contact contact) {
  String? pick(List<ContactEntry<String>> entries) {
    if (entries.isEmpty) return null;
    final preferred = [...entries]
      ..sort((a, b) => (a.pref ?? 101).compareTo(b.pref ?? 101));
    return preferred.first.value;
  }

  return pick(contact.email) ?? pick(contact.tel);
}

/// The people an item of the document (or todo file) at [itemLocator] is
/// offered (D41 §5): every contact of the open contacts sections with an
/// address, its reference written relative to the item's place.
List<TomPersonOffer> webworkContactOffers(
  WebworkAppState app, {
  required String itemLocator,
}) {
  final seen = <String>{};
  return [
    for (final source in webworkContactsSources(app))
      for (final contact in webworkContactsOf(
        webworkContactsSectionOf(app, source)!,
      ))
        if (webworkContactAddress(contact) case final address?)
          if (seen.add('${source.locator}#${contact.uid}'))
            TomPersonOffer(
              name: contact.displayName,
              address: address,
              contact: webworkContactRef(
                itemLocator: itemLocator,
                contactsLocator: source.locator,
                uid: contact.uid,
              ),
              detail: contact.org?.value.name ?? source.label,
            ),
  ];
}

/// A contact found by a reference: where it is and its record.
class WebworkFoundContact {
  const WebworkFoundContact(this.source, this.contact);

  final WebworkContactsSource source;
  final Contact contact;
}

/// The contact the reference [ref], stored by an item at [itemLocator],
/// resolves to (D41 §5): the record of its `UID` in the named document's
/// contacts sections; null when the document is not open or holds none.
WebworkFoundContact? webworkResolveContact(
  WebworkAppState app,
  String ref, {
  required String itemLocator,
}) {
  final resolved = webworkResolveContactRef(ref, itemLocator: itemLocator);
  if (resolved == null) return null;
  for (final source in webworkContactsSources(app)) {
    if (source.locator != resolved.locator) continue;
    for (final contact in webworkContactsOf(
      webworkContactsSectionOf(app, source)!,
    )) {
      if (contact.uid == resolved.uid) {
        return WebworkFoundContact(source, contact);
      }
    }
  }
  return null;
}

/// How an item names a contact.
enum WebworkMentionKind {
  /// A people field holds a reference to it.
  person,

  /// A `related` entry names it.
  related,

  /// The item's text links to it.
  inText,

  /// A people field holds one of its addresses but no reference:
  /// **Link to contact** writes it.
  unlinked,
}

/// An item that names a contact.
class WebworkContactMention {
  const WebworkContactMention({
    required this.item,
    required this.label,
    required this.kind,
    this.address,
    this.fileItem,
  });

  /// The item: in a document, its locator and id; in a todo file, the
  /// file's path and the item's id.
  final WebworkItemRef item;
  final String label;
  final WebworkMentionKind kind;

  /// The address an [WebworkMentionKind.unlinked] mention holds.
  final String? address;

  /// The item as the areas gather it, when it is a todo file's: written
  /// through its home store.
  final WebworkGatheredItem? fileItem;

  /// The todo file the item is in; null for a document's item.
  String? get todoFile => fileItem?.todoFile;
}

/// Every item of [document]: its sections and their light items.
Iterable<TomItem> webworkItemsOf(WebworkDocument document) sync* {
  Iterable<TomItem> below(TomItem item) sync* {
    for (final child in item.container?.children ?? const <TomItemChild>[]) {
      if (child is TomItemInline) {
        yield child.item;
        yield* below(child.item);
      }
    }
  }

  for (final section in document.sections.values) {
    yield section;
    for (final child in section.children) {
      final item = child.item;
      if (item == null) continue;
      yield item;
      yield* below(item);
    }
  }
}

List<TomItemAddress> _addressesOf(TomItem item) => [
  ...item.assignees,
  if (item.people case final people?) ...[
    ?people.from,
    ...people.to,
    ...people.cc,
    ...people.bcc,
  ],
];

/// The items of the open documents that name [contact] of [source] (D41
/// §7's Links tab): through a people field, a `related` entry or a link in
/// their text; and those whose people fields hold one of its addresses
/// without a reference ([WebworkMentionKind.unlinked]).
List<WebworkContactMention> webworkContactMentions(
  WebworkAppState app,
  WebworkContactsSource source,
  Contact contact,
) {
  bool names(String? ref, String locator) {
    if (ref == null) return false;
    final resolved = webworkResolveContactRef(ref, itemLocator: locator);
    return resolved != null &&
        resolved.locator == source.locator &&
        resolved.uid == contact.uid;
  }

  final addresses = {
    for (final e in [...contact.email, ...contact.tel])
      e.value.trim().toLowerCase(),
  };
  ({WebworkMentionKind kind, String? address})? mentionOf(
    TomItem item,
    String locator,
  ) {
    final people = _addressesOf(item);
    if (people.any((a) => names(a.contact, locator))) {
      return (kind: WebworkMentionKind.person, address: null);
    }
    if (item.links.related.any((r) => names(r.ref, locator))) {
      return (kind: WebworkMentionKind.related, address: null);
    }
    if (_linksInText(item, contact.uid).any((r) => names(r, locator))) {
      return (kind: WebworkMentionKind.inText, address: null);
    }
    for (final a in people) {
      if (a.contact == null &&
          addresses.contains(a.address.trim().toLowerCase())) {
        return (kind: WebworkMentionKind.unlinked, address: a.address);
      }
    }
    return null;
  }

  String labelOf(TomItem item) =>
      item.headline.isEmpty ? item.id : item.headline;

  final mentions = <WebworkContactMention>[];
  for (final MapEntry(key: locator, value: document)
      in app.workspace.documents.entries) {
    for (final item in webworkItemsOf(document)) {
      if (item.id == source.sectionId && locator == source.locator) continue;
      if (mentionOf(item, locator) case final found?) {
        mentions.add(
          WebworkContactMention(
            item: WebworkItemRef(locator: locator, itemId: item.id),
            label: labelOf(item),
            kind: found.kind,
            address: found.address,
          ),
        );
      }
    }
  }
  // The gathered todo files' items: a reference there is relative to the
  // file (as webworkContactOffers writes it).
  for (final gathered in webworkGather(app, webworkContactsAreaId).items) {
    final file = gathered.todoFile;
    if (file == null) continue;
    final item = gathered.entry.payload;
    if (mentionOf(item, file) case final found?) {
      mentions.add(
        WebworkContactMention(
          item: WebworkItemRef(locator: file, itemId: item.id),
          label: labelOf(item),
          kind: found.kind,
          address: found.address,
          fileItem: gathered,
        ),
      );
    }
  }
  return mentions;
}

/// The link targets in [item]'s text that end in `#<uid>`.
Iterable<String> _linksInText(TomItem item, String uid) sync* {
  final text = [
    item.description ?? '',
    if (item is WebworkSection) '${item.content}',
  ].join('\n');
  final needle = '#$uid';
  var at = text.indexOf(needle);
  while (at >= 0) {
    var start = at;
    while (start > 0 && !_endsLink(text.codeUnitAt(start - 1))) {
      start--;
    }
    yield text.substring(start, at + needle.length);
    at = text.indexOf(needle, at + needle.length);
  }
}

bool _endsLink(int c) =>
    c == 0x20 || // space
    c == 0x0A || // newline
    c == 0x28 || // (
    c == 0x22 || // "
    c == 0x27 || // '
    c == 0x5B || // [
    c == 0x3C || // <
    c == 0x2C || // ,
    c == 0x7B; // {

/// **Link to contact** (D41 §5): writes the reference to [contact] of
/// [source] into every people field of the item [mention] names that holds
/// one of its addresses without a reference, as one undoable step — a
/// document's item through the document, a todo file's through its home
/// store, the reference then relative to the file. Answers whether the item
/// changed.
Future<bool> webworkLinkToContact(
  WebworkAppState app,
  WebworkContactMention mention,
  WebworkContactsSource source,
  Contact contact,
) async {
  final locator = mention.item.locator;
  final ref = webworkContactRef(
    itemLocator: locator,
    contactsLocator: source.locator,
    uid: contact.uid,
  );
  if (mention.fileItem case final fileItem?) {
    if (!_relinks(fileItem.entry.payload, contact)) return false;
    return webworkWriteTodoItem(
      app,
      fileItem,
      (draft) => _relink(draft, contact, ref),
      label: const ForgeText.id('contacts.linkToContactText.label'),
    );
  }
  final document = app.workspace.documents[locator];
  if (document == null || app.isReadOnly(locator)) return false;
  final item = document.item(mention.item.itemId);
  if (item == null || !_relinks(item, contact)) return false;
  final draft = TomItem.fromMap(item.toMap());
  _relink(draft, contact, ref);
  document.writeItem(draft);
  return true;
}

Set<String> _addressSet(Contact contact) => {
  for (final e in [...contact.email, ...contact.tel])
    e.value.trim().toLowerCase(),
};

bool _unlinkedOf(TomItemAddress a, Set<String> addresses) =>
    a.contact == null && addresses.contains(a.address.trim().toLowerCase());

/// Whether [item] holds an address of [contact] without a reference.
bool _relinks(TomItem item, Contact contact) {
  final addresses = _addressSet(contact);
  return _addressesOf(item).any((a) => _unlinkedOf(a, addresses));
}

/// Writes [ref] into every people field of [draft] that holds an address of
/// [contact] without a reference.
void _relink(TomItem draft, Contact contact, String ref) {
  final addresses = _addressSet(contact);
  TomItemAddress link(TomItemAddress a) => _unlinkedOf(a, addresses)
      ? TomItemAddress(
          address: a.address,
          name: a.name ?? contact.displayName,
          contact: ref,
        )
      : a;
  draft.assignees = [for (final a in draft.assignees) link(a)];
  if (draft.people case final people?) {
    draft.people = TomItemPeople(
      from: people.from == null ? null : link(people.from!),
      to: [for (final a in people.to) link(a)],
      cc: [for (final a in people.cc) link(a)],
      bcc: [for (final a in people.bcc) link(a)],
      unknownFields: people.unknownFields,
    );
  }
}
