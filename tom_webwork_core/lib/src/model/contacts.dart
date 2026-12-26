import 'package:tom_contacts_model/tom_contacts_model.dart'
    show
        Contact,
        ContactsFormatException,
        ContactsImportPlan,
        ContactsSectionCodec,
        VCardCodec;

import 'document.dart' show webworkWriteContent;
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
