import 'package:tom_contacts_model/tom_contacts_model.dart'
    show Contact, ContactsFormatException, ContactsSectionCodec;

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
