import 'package:tom_contacts_model/tom_contacts_model.dart'
    show
        Contact,
        ContactsFormatException,
        ContactsImportPlan,
        ContactsSectionCodec,
        VCardCodec;

import 'document.dart' show webworkWriteContent;
import 'locator.dart' show webworkAbsoluteLocator, webworkRelativeLocator;
import 'mutation.dart' show WebworkSectionEdit;
import 'section.dart';

/// The contact records of a contacts section (D1 §7.12, D41), read through
/// `tom_contacts_model`'s map form; a record that does not read (no `uid`,
/// a value of the wrong shape) is left out, so a search or a print shows
/// the others.
List<Contact> webworkContactsOf(WebworkSection section) {
  final list = section.content[ContactsSectionCodec.bodyKey];
  if (list is! List) return const [];
  const codec = ContactsSectionCodec();
  return [for (var i = 0; i < list.length; i++) ?_read(codec, list[i], i)];
}

Contact? _read(ContactsSectionCodec codec, Object? record, int index) {
  try {
    return codec.recordFromMap(record, path: 'contacts[$index]');
  } on ContactsFormatException {
    return null;
  }
}

/// A contacts body in its canonical form: `tom_contacts_model`'s map form,
/// key order and all. A body that does not read is returned as it is — a
/// save never fails over a record it can still write back.
Map<String, Object?> webworkNormalizeContactsBody(Map<String, Object?> body) {
  try {
    return const ContactsSectionCodec().normalize(body);
  } on ContactsFormatException {
    return body;
  }
}

/// What importing a `.vcf` file into a contacts section does (D41 §5): each
/// card matched by `UID`, a known one updating its record, an unknown one
/// added. Built by [webworkPlanContactsImport]; [apply] writes it.
final class WebworkContactsImport {
  WebworkContactsImport._(this._section, this._plan);

  final WebworkSection _section;
  final ContactsImportPlan _plan;

  /// Cards the section did not hold.
  int get added => _plan.added.length;

  /// Records a card changes.
  int get updated => _plan.updated.length;

  /// Cards or lines the file held that could not be read.
  int get problems => _plan.problems.length;

  /// Whether applying changes the section.
  bool get changesAnything => _plan.changesAnything;

  /// The plan itself, for the review an import shows before it applies
  /// (D41 §4): what is new, updated, unchanged and not readable.
  ContactsImportPlan get plan => _plan;

  /// Writes the imported list into the section as one undoable step (D2 §2.3
  /// `updateContent`); null when nothing changes.
  WebworkSectionEdit? apply() {
    if (!changesAnything) return null;
    return webworkWriteContent(_section, {
      ..._section.content,
      ...const ContactsSectionCodec().encode(_plan.apply()),
    });
  }
}

/// What importing the vCard text [vcf] into the contacts [section] would do.
WebworkContactsImport webworkPlanContactsImport(
  WebworkSection section,
  String vcf,
) => WebworkContactsImport._(
  section,
  ContactsImportPlan(webworkContactsOf(section), VCardCodec().decode(vcf)),
);

/// Writes [contact] into the contacts [section] as one undoable step (D2
/// §2.3 `updateContent`): the record with its `UID` replaced in place, else
/// appended. Every other record is kept as written, one that does not read
/// included. Null when the record is already as given.
WebworkSectionEdit? webworkPutContact(WebworkSection section, Contact contact) {
  const codec = ContactsSectionCodec();
  final records = _recordsOf(section);
  final map = codec.recordToMap(contact);
  final at = records.indexWhere((r) => _uidOf(r) == contact.uid);
  if (at >= 0 && webworkContactsOf(section).contains(contact)) return null;
  final next = [...records];
  if (at >= 0) {
    next[at] = map;
  } else {
    next.add(map);
  }
  return _writeRecords(section, next);
}

/// Removes the record of [uid] from the contacts [section] as one undoable
/// step; null when the section holds none.
WebworkSectionEdit? webworkRemoveContact(WebworkSection section, String uid) {
  final records = _recordsOf(section);
  final next = [
    for (final r in records)
      if (_uidOf(r) != uid) r,
  ];
  if (next.length == records.length) return null;
  return _writeRecords(section, next);
}

List<Object?> _recordsOf(WebworkSection section) =>
    switch (section.content[ContactsSectionCodec.bodyKey]) {
      final List<Object?> list => list,
      _ => const [],
    };

Object? _uidOf(Object? record) => record is Map ? record['uid'] : null;

WebworkSectionEdit? _writeRecords(WebworkSection section, List<Object?> next) =>
    webworkWriteContent(section, {
      ...section.content,
      ContactsSectionCodec.bodyKey: next,
    });

/// The reference to the contact [uid] of the contacts document
/// [contactsLocator] as an item in the document [itemLocator] stores it
/// (D41 §5): `[<contacts document>]#<UID>`, the document written relative
/// to the item's and left out when it is the same document.
String webworkContactRef({
  required String itemLocator,
  required String contactsLocator,
  required String uid,
}) => contactsLocator == itemLocator
    ? '#$uid'
    : '${webworkRelativeLocator(from: itemLocator, to: contactsLocator)}#$uid';

/// The contacts document and `UID` a stored contact reference [ref] names,
/// as seen from the item's document [itemLocator]; null when [ref] is no
/// contact reference. A git locator's branch is cut at `#` too, so the UID
/// is what follows the last `#`.
({String locator, String uid})? webworkResolveContactRef(
  String ref, {
  required String itemLocator,
}) {
  final hash = ref.lastIndexOf('#');
  if (hash < 0 || hash == ref.length - 1) return null;
  final document = ref.substring(0, hash);
  return (
    locator: document.isEmpty
        ? itemLocator
        : webworkAbsoluteLocator(base: itemLocator, ref: document),
    uid: ref.substring(hash + 1),
  );
}
