/// 05a_woneb4: a contacts section's body is `tom_contacts_model`'s map form
/// (D1 §7.12, D41 §8) — written in its key order, read for search and print
/// through the module, a record that does not read kept on save.
library;

import 'package:test/test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _id = 'b4000000-0000-4000-8000-000000000001';
final _t0 = DateTime.utc(2026, 12, 16, 9);

WebworkSection _contacts(List<Object?> records) => WebworkSection(
  id: _id,
  headline: 'People',
  type: WebworkBodyKind.contacts,
  created: _t0,
  updated: _t0,
  content: {'contacts': records},
);

void main() {
  const codec = WebworkSectionCodec();

  test('WONEB4-1: the body is written in the module\'s record and entry key '
      'order', () {
    final body = const ContactsSectionCodec().encode([
      const Contact(
        uid: 'urn:uuid:a',
        email: [
          ContactEntry('a@x.example', pref: 1, type: ['work']),
        ],
        fn: ContactValue('Ada', params: {'LANGUAGE': 'en'}),
        org: ContactValue(ContactOrg('Engines')),
      ),
    ]);
    // Keys handed in out of order come back in the module's order.
    final shuffled = {
      'contacts': [
        {
          for (final e
              in ((body['contacts']! as List).single as Map).entries
                  .toList()
                  .reversed)
            e.key: e.value,
        },
      ],
    };
    final fragment = codec.encode(_contacts(shuffled['contacts']!));
    expect(
      fragment,
      contains(
        '  contacts:\n'
        '    - uid: "urn:uuid:a"\n'
        '      fn:\n'
        '        value: Ada\n'
        '        params:\n'
        '          LANGUAGE: en\n'
        '      email:\n'
        '        - value: a@x.example\n'
        '          type:\n'
        '            - work\n'
        '          pref: 1\n'
        '      org: Engines\n',
      ),
    );
    final back = codec.decode(fragment);
    expect(_contactsOf(back).single.fn?.params, {'LANGUAGE': 'en'});
  });

  test('WONEB4-2: search and print read each contact\'s name as shown, its '
      'structured name when it has no FN', () {
    final section = _contacts([
      {'uid': 'a', 'fn': 'Ada Lovelace'},
      {
        'uid': 'b',
        'n': {'family': 'Hopper', 'given': 'Grace'},
      },
    ]);
    expect(webworkSectionPlainText(section), 'Ada Lovelace Grace Hopper');
  });

  test('WONEB4-3: a record without a uid is left out of the search and kept '
      'by a save', () {
    final section = _contacts([
      {'fn': 'No id'},
      {'uid': 'b', 'fn': 'Bob'},
    ]);
    expect(webworkSectionPlainText(section), 'Bob');
    expect(codec.encode(section), contains('fn: No id'));
  });
}

/// The contacts of a decoded section, read through the module.
List<Contact> _contactsOf(WebworkSection section) =>
    const ContactsSectionCodec().decode(section.content);
