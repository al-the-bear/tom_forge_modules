/// 05a_woneb11: an unknown key inside an item extension (`people`, `mail`,
/// `issue`) is preserved verbatim and written after the known keys, sorted by
/// code point (format spec §3.5) — through a bundle and a KDBX container, on a
/// section and on an inline light item — and `people` and `mail` merge it key
/// by key like the known ones (§8.3).
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

const codec = WebworkSectionCodec();
const bundles = WebworkBundleStore();
final kdbx = WebworkKdbxStore();
final creds = Credentials(ProtectedValue.fromString('woneb11'));
final t1 = DateTime.utc(2026, 12, 16, 12);

const idList = 'list-1';
const idLight = 'light-1';

/// The list section's fragment, its own extensions and its light item's each
/// carrying a key no reader of this format knows.
String _fragment({
  Object peopleZeta = 1,
  String mailFuture = 'kept',
  String lightFuture = 'kept',
}) =>
    '''
id: $idList
item_types: []
title: Errands
created: "2026-12-15T09:00:00Z"
updated: "2026-12-15T09:00:00Z"
body_type: "application/vnd.tom.webwork.list+yaml"
children:
  - id: $idLight
    title: Milk
    status: not-started
    created: "2026-12-15T09:00:00Z"
    updated: "2026-12-15T09:00:00Z"
    people:
      to:
        - address: b@example.org
      later: x
    mail:
      future: $lightFuture
    issue:
      unknown_key: 7
people:
  from:
    address: a@example.org
  alpha: first
  zeta: $peopleZeta
mail:
  message_id: "<m@example.org>"
  future: $mailFuture
issue:
  severity: high
  triage:
    by: bot
''';

WebworkDocument _document(String fragment) =>
    WebworkDocument.of(rootId: idList, sections: [codec.decode(fragment)]);

void main() {
  test('WONEB11-1: the fragment is the codec\'s own: decoding and encoding it '
      'gives it back byte for byte', () {
    final fragment = _fragment();
    expect(codec.encode(codec.decode(fragment)), fragment);
  });

  test('WONEB11-2: the unknown keys reach the model, on the section and on '
      'the light item', () {
    final section = codec.decode(_fragment());
    expect(section.people!.unknownFields, {'alpha': 'first', 'zeta': 1});
    expect(section.mail!.unknownFields, {'future': 'kept'});
    expect(section.issue!.unknownFields, {
      'triage': {'by': 'bot'},
    });
    final light = section.children.single.item!;
    expect(light.people!.unknownFields, {'later': 'x'});
    expect(light.mail!.unknownFields, {'future': 'kept'});
    expect(light.issue!.unknownFields, {'unknown_key': 7});
  });

  test('WONEB11-3: a bundle keeps every unknown key byte for byte', () async {
    final medium = TomMemoryBundleMedium();
    await bundles.save(_document(_fragment()), medium, now: t1);
    final back = await bundles.load(medium);
    expect(codec.encode(back.sections[idList]!), _fragment());
  });

  test(
    'WONEB11-4: a KDBX container keeps every unknown key byte for byte',
    () async {
      final file = kdbx.create(_document(_fragment()), creds);
      final back = kdbx.read(
        await kdbx.load(await kdbx.saveBytes(file), creds),
      );
      expect(codec.encode(back.sections[idList]!), _fragment());
    },
  );

  test('WONEB11-5: people and mail merge an unknown key key by key, on a '
      'section and on a light item', () {
    final base = _document(_fragment());
    // Ours changes an unknown people key; theirs a known people key and the
    // light item's unknown mail key. Neither touches what the other did.
    final ours = _document(_fragment(peopleZeta: 2));
    final theirs = _document(
      _fragment(lightFuture: 'changed').replaceFirst(
        '    address: a@example.org',
        '    address: c@example.org',
      ),
    );
    final result = webworkMergeDocuments(ours, theirs, base: base);
    expect(result.conflicts, isEmpty);
    final merged = result.merged.sections[idList]!;
    expect(merged.people!.unknownFields, {'alpha': 'first', 'zeta': 2});
    expect(merged.people!.from!.address, 'c@example.org');
    expect(merged.children.single.item!.mail!.unknownFields, {
      'future': 'changed',
    });
    expect(
      codec.encode(merged),
      _fragment(peopleZeta: 2, lightFuture: 'changed').replaceFirst(
        '    address: a@example.org',
        '    address: c@example.org',
      ),
    );
  });

  test('WONEB11-6: both sides changing one unknown key differently is a '
      'conflict, as for a known key', () {
    final base = _document(_fragment());
    final ours = _document(_fragment(mailFuture: 'ours'));
    final theirs = _document(_fragment(mailFuture: 'theirs'));
    final result = webworkMergeDocuments(ours, theirs, base: base);
    expect(result.conflicts, hasLength(1));
  });
}
