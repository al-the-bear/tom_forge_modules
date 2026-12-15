/// webwork 05a_woneb2 — the D2 §2.3 item operations (format 2.0).
///
/// Each operation is one undo step on the document's history, undone and
/// redone here, and emits the §8.2 event of the write it is built from:
/// `metaChanged` for a section's record, `childrenChanged` for the holder of
/// a light item. Containment is acyclic (D5 §6), dependencies need not be.
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const idRoot = 'b3000000-0000-4000-8000-000000000001';
const idList = 'b3000000-0000-4000-8000-000000000002';
const idJournal = 'b3000000-0000-4000-8000-000000000003';
const idNote = 'b3000000-0000-4000-8000-000000000004';
const idOther = 'b3000000-0000-4000-8000-000000000005';

TomItem light(String id, String headline, {String? description}) =>
    TomItem(id: id, headline: headline, description: description);

/// root → list (a, b → c), journal, note (md).
WebworkDocument fixture() {
  final b = light(
    'b',
    'Bread',
  )..container = TomItemContainer(children: [TomItemInline(light('c', 'Rye'))]);
  return WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
        children: const [
          WebworkChild(ref: WebworkRef.section(idList)),
          WebworkChild(ref: WebworkRef.section(idJournal)),
          WebworkChild(ref: WebworkRef.section(idNote)),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idList,
        headline: 'Errands',
        type: WebworkBodyKind.list,
        children: webworkInlineItems([
          light('a', 'Stamps', description: 'First line\nSecond line'),
          b,
        ]),
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idJournal,
        headline: 'Diary',
        type: WebworkBodyKind.journal,
        content: const {
          'members': [
            {r'$ref': '#a'},
          ],
        },
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idNote,
        headline: 'Note',
        type: WebworkBodyKind.md,
        content: WebworkTextBody.of('Hello\n'),
      ),
    )
    ..markClean();
}

/// [document] with a history, and the §8.2 events it emits.
({WebworkUndoStack history, List<WebworkChangeEvent> events}) follow(
  WebworkDocument document,
) {
  final events = <WebworkChangeEvent>[];
  document.changes.listen(events.add);
  final history = WebworkUndoStack(document);
  addTearDown(history.dispose);
  return (history: history, events: events);
}

List<String> ids(WebworkDocument d, String section) => [
  for (final c in d.sections[section]!.children)
    c.isInline ? c.item!.id : '#${c.ref.sectionId}',
];

void main() {
  group('reading', () {
    test('WONEBF2-R1: item and holderOf answer sections and light items at '
        'any depth', () {
      final d = fixture();
      expect(d.item(idNote), same(d.sections[idNote]));
      expect(d.item('a')!.headline, 'Stamps');
      expect(d.item('c')!.headline, 'Rye');
      expect(d.holderOf('c')!.id, idList);
      expect(d.item('nope'), isNull);
    });
  });

  group('creating and deleting', () {
    test('WONEBF2-C1: createItem puts a light item in a section or in a light '
        'item, one undo step each', () async {
      final d = fixture();
      final f = follow(d);
      d.createItem(idList, index: 1, id: 'n', headline: 'Milk');
      expect(ids(d, idList), ['a', 'n', 'b']);
      expect(f.events.last.kind, WebworkChangeKind.childrenChanged);
      d.createItem('b', id: 'd', headline: 'Sourdough');
      expect(
        [
          for (final c in d.item('b')!.container!.children)
            (c as TomItemInline).item.id,
        ],
        ['c', 'd'],
      );
      expect(f.history.undoCount, 2);
      await f.history.undo();
      expect(d.item('d'), isNull);
      await f.history.undo();
      expect(ids(d, idList), ['a', 'b']);
      await f.history.redo();
      expect(ids(d, idList), ['a', 'n', 'b']);
      expect(
        () => d.createItem(idList, id: 'a'),
        throwsArgumentError,
        reason: 'an id is unique in the document (format spec §3.7)',
      );
    });

    test('WONEBF2-C2: deleteItem removes a light item with its memberships; a '
        'container listing it keeps the entry, shown as missing', () async {
      final d = fixture();
      final f = follow(d);
      d.addMembership('a', const WebworkRef.section(idJournal), order: '1');
      d.deleteItem('a');
      expect(d.item('a'), isNull);
      expect(d.sections[idJournal]!.content['members'], [
        {r'$ref': '#a'},
      ], reason: 'format spec §3.8: the entry stays until it is removed');
      await f.history.undo();
      expect(d.item('a')!.memberships.single.ref, '#$idJournal');
      await f.history.redo();
      expect(d.item('a'), isNull);
    });

    test('WONEBF2-C3: deleteItem of a section is deleteSection, its slots '
        'with it', () async {
      final d = fixture();
      final f = follow(d);
      d.deleteItem(idNote);
      expect(d.sections.containsKey(idNote), isFalse);
      expect(ids(d, idRoot), ['#$idList', '#$idJournal']);
      await f.history.undo();
      expect(ids(d, idRoot), ['#$idList', '#$idJournal', '#$idNote']);
    });
  });

  group('stored types', () {
    test('WONEBF2-T1: addItemType and removeItemType on a light item and on a '
        'section, in the stored order', () async {
      final d = fixture();
      final f = follow(d);
      d.addItemType('a', 'reminder');
      d.addItemType('a', 'todo');
      expect(d.item('a')!.itemTypes, ['todo', 'reminder']);
      d.addItemType(idNote, 'todo');
      expect(d.sections[idNote]!.itemTypes, ['todo']);
      expect(f.events.last.kind, WebworkChangeKind.metaChanged);
      d.addItemType('b', 'reminder', origin: WebworkChangeOrigin.merge);
      expect(f.events.last.origin, WebworkChangeOrigin.merge);
      await f.history.undo();
      d.removeItemType('a', 'todo');
      expect(d.item('a')!.itemTypes, ['reminder']);
      await f.history.undo();
      expect(d.item('a')!.itemTypes, ['todo', 'reminder']);
      await f.history.redo();
      expect(d.item('a')!.itemTypes, ['reminder']);
    });

    test('WONEBF2-T2: a computed type is refused, naming what it is computed '
        'from', () {
      final d = fixture();
      expect(
        () => d.addItemType('a', 'journal-entry'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => '${e.message}',
            'message',
            contains('journal'),
          ),
        ),
      );
      expect(
        () => d.removeItemType('a', 'email'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => '${e.message}',
            'message',
            contains('mail extension'),
          ),
        ),
      );
    });
  });

  group('extensions', () {
    test('WONEBF2-E1: an extension is added and removed in place, the id '
        'kept; mail brings and takes the computed email type', () async {
      final d = fixture();
      final f = follow(d);
      d.addExtension(
        'a',
        TomItemExtension.mail,
        value: TomItemMail(messageId: '<m1@example.org>'),
      );
      expect(d.item('a')!.mail!.messageId, '<m1@example.org>');
      expect(d.item('a')!.types(), contains(TomItemType.email));
      expect(ids(d, idList), ['a', 'b'], reason: 'in place, the id kept');
      d.removeExtension('a', TomItemExtension.mail);
      expect(d.item('a')!.mail, isNull);
      expect(d.item('a')!.types(), isNot(contains(TomItemType.email)));
      await f.history.undo();
      expect(d.item('a')!.mail, isNotNull);
      await f.history.redo();
      expect(d.item('a')!.mail, isNull);
    });

    test('WONEBF2-E2: removing a container that holds children is refused; a '
        'wrong value is refused', () {
      final d = fixture();
      expect(
        () => d.removeExtension('b', TomItemExtension.container),
        throwsStateError,
      );
      expect(
        () => d.removeExtension(idList, TomItemExtension.container),
        throwsStateError,
      );
      expect(
        () =>
            d.addExtension('a', TomItemExtension.people, value: TomItemMail()),
        throwsArgumentError,
      );
      // A group is written only with a key set (format spec §3.5), so an
      // extension is added with its value.
      d.addExtension(
        'a',
        TomItemExtension.people,
        value: TomItemPeople(
          to: [const TomItemAddress(address: 'ann@example.org')],
        ),
      );
      expect(d.item('a')!.people!.to.single.address, 'ann@example.org');
    });
  });

  group('memberships', () {
    test('WONEBF2-M1: add, reorder and remove a membership with its order '
        'key, each one undo step', () async {
      final d = fixture();
      final f = follow(d);
      const journal = WebworkRef.section(idJournal);
      d.addMembership('b', journal, order: '2026-12-15T09:00Z');
      expect(d.item('b')!.memberships.single.order, '2026-12-15T09:00Z');
      d.updateMembershipOrder('b', journal, '2026-12-16T09:00Z');
      expect(d.item('b')!.memberships.single.order, '2026-12-16T09:00Z');
      d.removeMembership('b', journal);
      expect(d.item('b')!.memberships, isEmpty);
      expect(ids(d, idList), [
        'a',
        'b',
      ], reason: 'a membership is no structure');
      expect(f.history.undoCount, 3);
      await f.history.undo();
      await f.history.undo();
      expect(d.item('b')!.memberships.single.order, '2026-12-15T09:00Z');
      await f.history.redo();
      expect(d.item('b')!.memberships.single.order, '2026-12-16T09:00Z');
    });

    test('WONEBF2-M2: a membership is in a list, journal or mindmap; a '
        'reorder names an existing one', () {
      final d = fixture();
      expect(
        () => d.addMembership('a', const WebworkRef.section(idNote)),
        throwsArgumentError,
      );
      expect(
        () => d.updateMembershipOrder(
          'a',
          const WebworkRef.section(idJournal),
          'x',
        ),
        throwsArgumentError,
      );
    });

    test('WONEBF2-M3: a membership that makes an item contain itself is '
        'refused, naming the cycle', () {
      final d = fixture();
      // The journal becomes a child of the list; the list a member of the
      // journal would contain itself.
      d.insertChild(idList, null, const WebworkRef.section(idJournal));
      expect(
        () => d.addMembership(idList, const WebworkRef.section(idJournal)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('Diary'), contains('Errands')),
          ),
        ),
      );
      expect(d.sections[idList]!.memberships, isEmpty);
    });
  });

  group('containment is acyclic', () {
    test('WONEBF2-Y1: insertChild and moveChild refuse a slot that makes a '
        'section contain itself, naming the chain', () {
      final d = fixture();
      expect(
        () => d.insertChild(idList, null, const WebworkRef.section(idRoot)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('Errands → Root → Errands'),
          ),
        ),
      );
      expect(
        () => d.insertChild(idNote, null, const WebworkRef.section(idNote)),
        throwsStateError,
      );
      d.attachSection(
        WebworkSection(
          id: idOther,
          headline: 'Other',
          type: WebworkBodyKind.container,
        ),
      );
      d.insertChild(idNote, null, const WebworkRef.section(idOther));
      // Moving the note's slot under Other would put the note inside itself.
      expect(() => d.moveChild(idRoot, 2, idOther, 0), throwsStateError);
      expect(ids(d, idRoot), ['#$idList', '#$idJournal', '#$idNote']);
    });

    test('WONEBF2-Y2: dependency cycles are accepted and reported', () {
      final d = fixture();
      d.updateItem('a', (i) => i.dependencies = ['b']);
      d.updateItem('b', (i) => i.blockedBy = ['a']);
      d.updateItem('c', (i) => i.dependencies = ['c']);
      final cycles = d.dependencyCycles();
      expect(
        cycles.map((c) => c.toSet()),
        containsAll([
          {'a', 'b'},
          {'c'},
        ]),
      );
      expect(cycles, hasLength(2));
    });
  });

  group('form', () {
    test(
      'WONEBF2-G1: growItem moves a light item into a Markdown part, id '
      'and place kept, the description its body, its children with it',
      () async {
        final d = fixture();
        final f = follow(d);
        d.growItem('b');
        final grown = d.sections['b']!;
        expect(grown.type, WebworkBodyKind.md);
        expect(grown.headline, 'Bread');
        expect(ids(d, idList), ['a', '#b']);
        expect(ids(d, 'b'), ['c'], reason: 'its inline children move with it');
        expect(f.history.undoCount, 1, reason: 'one group');
        await f.history.undo();
        expect(d.sections.containsKey('b'), isFalse);
        expect(ids(d, idList), ['a', 'b']);
        expect(d.item('c'), isNotNull);
        await f.history.redo();
        expect(d.sections.containsKey('b'), isTrue);
      },
    );

    test('WONEBF2-G2: the description becomes the body — Markdown text, or '
        'one rich-text paragraph per line — and is left empty', () {
      final md = fixture()..growItem('a');
      expect(md.sections['a']!.body, 'First line\nSecond line');
      expect(md.sections['a']!.description, isNull);
      final rich = fixture()..growItem('a', kind: WebworkBodyKind.richtext);
      final blocks = rich.sections['a']!.content['blocks']! as List;
      expect(blocks, hasLength(2));
      expect(((blocks.last as Map)['data'] as Map)['delta'], [
        {'insert': 'Second line'},
      ]);
      expect(
        () => fixture().growItem('a', kind: WebworkBodyKind.spreadsheet),
        throwsArgumentError,
      );
      expect(() => fixture().growItem(idNote), throwsArgumentError);
    });

    test('WONEBF2-G3: a grown section survives a save and a load', () async {
      final d = fixture()..growItem('b');
      final medium = TomMemoryBundleMedium();
      await const WebworkBundleStore().save(d, medium);
      final loaded = await const WebworkBundleStore().load(medium);
      expect(loaded.sections['b']!.headline, 'Bread');
      expect(loaded.item('c')!.headline, 'Rye');
    });

    test('WONEBF2-G4: shrinkItem is the reverse, and refuses where format '
        'spec §3.7 does not allow it', () async {
      final d = fixture()..growItem('b');
      d.updateContent('b', WebworkTextBody.of(''));
      final f = follow(d);
      d.shrinkItem('b');
      expect(d.sections.containsKey('b'), isFalse);
      expect(ids(d, idList), ['a', 'b']);
      expect(d.item('c')!.headline, 'Rye');
      await f.history.undo();
      expect(d.sections.containsKey('b'), isTrue);

      expect(() => d.shrinkItem(idRoot), throwsStateError);
      expect(() => d.shrinkItem(idNote), throwsStateError, reason: 'a body');
      d.insertChild(idJournal, null, const WebworkRef.section('b'));
      expect(
        () => d.shrinkItem('b'),
        throwsStateError,
        reason: 'referenced by two slots',
      );
    });
  });

  group('moving between stores', () {
    test('WONEBF2-S1: moveItem asks to confirm exactly the fields the target '
        'cannot hold, then moves the item, one undo step', () async {
      final d = fixture();
      final f = follow(d);
      d.updateItem('a', (i) => i.workflow = TomItemWorkflow(userAction: true));
      final mail = TomInMemoryMailStore(storeId: 'mail:test');
      expect(d.fieldsLostMovingTo('a', mail), ['user_action']);
      await expectLater(
        d.moveItem('a', mail),
        throwsA(isA<TomItemMoveRefused>()),
      );
      expect(d.item('a'), isNotNull, reason: 'refused, nothing moved');

      final undoBefore = f.history.undoCount;
      final stored = await d.moveItem('a', mail, confirmLost: ['user_action']);
      expect(stored.item.id, 'a');
      expect(d.item('a'), isNull);
      expect((await mail.read('a'))!.item.workflow, isNull);
      expect(f.history.undoCount, undoBefore + 1, reason: 'one step');

      await f.history.undo();
      expect(d.item('a')!.headline, 'Stamps');
      expect(await mail.read('a'), isNull);
      await f.history.redo();
      expect(d.item('a'), isNull);
      expect(await mail.read('a'), isNotNull);
    });

    test('WONEBF2-S2: an item with a body cannot move into a store without '
        'one; the root never leaves', () async {
      final d = fixture();
      final mail = TomInMemoryMailStore();
      final bodiless = _MapStore(
        'bodiless',
        TomFieldSet(TomFieldSet.base.fields.difference({'body', 'body_type'})),
      );
      await expectLater(
        d.moveItem(
          idNote,
          bodiless,
          confirmLost: d.fieldsLostMovingTo(idNote, bodiless),
        ),
        throwsA(isA<TomItemMoveRefused>()),
      );
      await expectLater(
        d.moveItem(idRoot, mail),
        throwsA(isA<TomItemMoveRefused>()),
      );
    });

    test('WONEBF2-S3: moveItemFrom brings an item in, inline, and removes it '
        'from its store; undo puts it back there', () async {
      final d = fixture();
      final f = follow(d);
      final mail = TomInMemoryMailStore(
        items: [
          TomItem(
            id: 'm1',
            headline: 'Invoice',
            mail: TomItemMail(messageId: '<m1@example.org>'),
          ),
        ],
      );
      await d.moveItemFrom(mail, 'm1', holderId: idList, index: 0);
      expect(ids(d, idList), ['m1', 'a', 'b']);
      expect(d.item('m1')!.mail!.messageId, '<m1@example.org>');
      expect(await mail.read('m1'), isNull);
      expect(f.history.undoCount, 1);
      await f.history.undo();
      expect(d.item('m1'), isNull);
      expect((await mail.read('m1'))!.item.headline, 'Invoice');
      await f.history.redo();
      expect(d.item('m1'), isNotNull);
      expect(await mail.read('m1'), isNull);
    });
  });
}

/// A store holding [heldFields], for the refusals.
class _MapStore implements TomItemStore {
  _MapStore(this.storeId, this.heldFields);

  @override
  final String storeId;
  @override
  final TomFieldSet heldFields;
  @override
  bool get readOnly => false;

  final items = <String, TomItem>{};

  @override
  Future<TomStoredItem?> read(String id) async => items[id] == null
      ? null
      : TomStoredItem(items[id]!, TomItemHome(store: storeId));

  @override
  Stream<TomItem> readAll() => Stream.fromIterable(items.values);

  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) async {
    items[item.id] = item;
    return TomStoredItem(item, TomItemHome(store: storeId));
  }

  @override
  Future<bool> delete(String id) async => items.remove(id) != null;

  @override
  Stream<TomItemChange> watch() => const Stream.empty();
}
