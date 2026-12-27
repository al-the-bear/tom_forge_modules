/// 07_woneb10: the Contacts area's writes and references (D41 §5, §7) — a
/// contact put into a contacts section or removed from it, every other
/// record kept as written; the reference an item stores to a contact, the
/// document part relative to the item's and left out within one document.
library;

import 'package:test/test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _root = 'b1000000-0000-4000-8000-000000000001';
const _id = 'b1000000-0000-4000-8000-000000000002';

WebworkDocument _document(List<Object?> records) {
  final d = WebworkDocument(rootId: _root);
  d.attachSection(
    WebworkSection(
      id: _root,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
  );
  d.attachSection(
    WebworkSection(
      id: _id,
      headline: 'People',
      type: WebworkBodyKind.contacts,
      content: {'contacts': records},
    ),
  );
  d.markClean();
  return d;
}

const _ada = Contact(uid: 'urn:uuid:ada', fn: ContactValue('Ada'));

void main() {
  test('WONEB10-1: a new contact is appended, a known one replaced in place, '
      'a record that does not read kept [1227]', () {
    final broken = {'fn': 'no uid'};
    final document = _document([
      broken,
      const ContactsSectionCodec().recordToMap(_ada),
    ]);
    final section = document.sections[_id]!;
    expect(webworkPutContact(section, _ada), isNull, reason: 'unchanged');

    final edit = webworkPutContact(
      section,
      _ada.copyWith(title: const ContactValue('Countess')),
    );
    expect(edit, isNotNull);
    var records = document.sections[_id]!.content['contacts']! as List;
    expect(records.first, broken);
    expect((records[1] as Map)['title'], isNotNull);

    webworkPutContact(
      document.sections[_id]!,
      const Contact(uid: 'urn:uuid:bob', fn: ContactValue('Bob')),
    );
    expect(webworkContactsOf(document.sections[_id]!).map((c) => c.uid), [
      'urn:uuid:ada',
      'urn:uuid:bob',
    ]);
    records = document.sections[_id]!.content['contacts']! as List;
    expect(records.length, 3);
  });

  test('WONEB10-2: removing takes only that record; an unknown UID changes '
      'nothing [1227]', () {
    final document = _document([
      {'fn': 'no uid'},
      const ContactsSectionCodec().recordToMap(_ada),
    ]);
    expect(webworkRemoveContact(document.sections[_id]!, 'urn:uuid:x'), isNull);
    expect(webworkRemoveContact(document.sections[_id]!, _ada.uid), isNotNull);
    expect(document.sections[_id]!.content['contacts'], [
      {'fn': 'no uid'},
    ]);
  });

  test('WONEB10-3: a contact reference is relative to the item\'s document, '
      'without the document part inside one, and resolves back [1227]', () {
    expect(
      webworkContactRef(
        itemLocator: '/notes/work.webwork',
        contactsLocator: '/notes/work.webwork',
        uid: 'urn:uuid:ada',
      ),
      '#urn:uuid:ada',
    );
    final ref = webworkContactRef(
      itemLocator: '/notes/projects/a.webwork',
      contactsLocator: '/notes/contacts.webwork.kdbx',
      uid: 'urn:uuid:ada',
    );
    expect(ref, '../contacts.webwork.kdbx#urn:uuid:ada');
    expect(
      webworkResolveContactRef(ref, itemLocator: '/notes/projects/a.webwork'),
      (locator: '/notes/contacts.webwork.kdbx', uid: 'urn:uuid:ada'),
    );
    expect(
      webworkResolveContactRef('#urn:uuid:ada', itemLocator: '/x.webwork'),
      (locator: '/x.webwork', uid: 'urn:uuid:ada'),
    );
    expect(webworkResolveContactRef('no-ref', itemLocator: '/x'), isNull);
    // A git locator's branch is cut at `#` too.
    expect(
      webworkResolveContactRef(
        'git:https://h/r.git#main::c.webwork#urn:uuid:ada',
        itemLocator: '/x',
      )?.uid,
      'urn:uuid:ada',
    );
  });
}
