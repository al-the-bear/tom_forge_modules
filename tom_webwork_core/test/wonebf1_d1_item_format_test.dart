/// webwork 05a_woneb1 — D1 format 2.0, the item record (format spec §2, §3,
/// §5, §6, §7, §10; amended by 01a_woneb2).
///
///  (a) A section's fragment is its item in the todo model's flat form
///      (`TomItem.toMap`, webwork 05a_woneb15), `body_type` a MIME type, an
///      item that is no todo with `item_types: []` and no `status`.
///  (b) Every body type round-trips byte for byte — in a fragment, in a
///      bundle and in a KDBX container — and the two containers hold the
///      same fragment.
///  (c) A list's items are light items inline in its `children`, between the
///      reference slots of the items that grew; a light item holds no body.
///  (d) A body type Webwork has no kind for is kept byte for byte.
///  (e) An id that is not a UUID names a portable file and a UUIDv5 entry.
///  (f) An id named twice, a format-1 container and a light item with a body
///      are refused.
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

final t0 = DateTime.utc(2026, 12, 15, 9);
final t1 = DateTime.utc(2026, 12, 15, 10, 30);

const idRoot = 'b1000000-0000-4000-8000-000000000001';
const idList = 'b1000000-0000-4000-8000-000000000002';
const idGrown = 'b1000000-0000-4000-8000-000000000003';
const idNotes = 'b1000000-0000-4000-8000-000000000004';
const idScript = 'b1000000-0000-4000-8000-000000000005';
const idPdf = 'b1000000-0000-4000-8000-000000000006';
const idLater = 'b1000000-0000-4000-8000-000000000007';
const idBoard = 'b1000000-0000-4000-8000-000000000008';
const idJournal = 'b1000000-0000-4000-8000-000000000009';
const idMindmap = 'b1000000-0000-4000-8000-00000000000a';
const idSmart = 'b1000000-0000-4000-8000-00000000000b';
const idContacts = 'b1000000-0000-4000-8000-00000000000c';
const idStamps = '01a_woneb2_akrs-d1-amended-item-format-new';

const codec = WebworkSectionCodec();
final bundles = WebworkBundleStore();
final kdbx = WebworkKdbxStore();
final creds = Credentials(ProtectedValue.fromString('format-two'));

/// The list's items: a todo with planning, dependencies, links and a
/// multi-line description; a plain note; and a todo with a subtask.
List<TomItem> listItems() => [
  TomItem(
    id: 'i1',
    headline: 'Buy stamps',
    description: 'At the post office.\nBring the parcel.',
    status: TomTodoStatus.notStarted,
    priority: TomTodoPriority.high,
    due: DateTime.utc(2026, 12, 20),
    tags: ['errand'],
    blockedBy: ['#i2'],
    links: TomItemLinks(
      external: [TomTodoReference(url: 'https://example.org')],
    ),
    created: t0,
    updated: t0,
  ),
  TomItem(
    id: 'i2',
    itemTypes: const [],
    status: TomTodoStatus.none,
    headline: 'A note',
    created: t0,
    updated: t0,
  ),
  TomItem(
    id: 'i3',
    headline: 'Pack',
    created: t0,
    updated: t0,
    container: TomItemContainer(
      children: [
        TomItemInline(
          TomItem(id: 'i3a', headline: 'Find a box', created: t0, updated: t0),
        ),
      ],
    ),
  ),
];

WebworkDocument document() {
  final items = listItems();
  final doc = WebworkDocument(rootId: idRoot);
  doc
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Everything',
        type: WebworkBodyKind.container,
        created: t0,
        updated: t0,
        children: [
          for (final id in [
            idList,
            idNotes,
            idScript,
            idPdf,
            idLater,
            idBoard,
            idJournal,
            idMindmap,
            idSmart,
            idContacts,
            idStamps,
          ])
            WebworkChild(ref: WebworkRef.section(id)),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idList,
        headline: 'Errands',
        type: WebworkBodyKind.list,
        created: t0,
        updated: t1,
        content: const {'sort': 'due'},
        presentation: const WebworkPresentation(
          colour: '#3A7BD5',
          icon: 'cart',
        ),
        children: [
          WebworkChild.inline(items[0]),
          WebworkChild(ref: WebworkRef.section(idGrown)),
          WebworkChild.inline(items[1]),
          WebworkChild.inline(items[2]),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idGrown,
        headline: 'Plan the trip',
        type: WebworkBodyKind.md,
        created: t0,
        updated: t0,
        content: WebworkTextBody.of('# Trip\n\nBook the **train**.\n'),
        record: TomItem(
          id: idGrown,
          headline: 'Plan the trip',
          status: TomTodoStatus.inProgress,
        ),
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idNotes,
        headline: 'Notes',
        type: WebworkBodyKind.md,
        created: t0,
        updated: t0,
        content: WebworkTextBody.of('One line'),
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idScript,
        headline: 'Tidy',
        type: WebworkBodyKind.script,
        created: t0,
        updated: t0,
        content: const {'language': 'dart', 'source': 'void main() {}\n'},
      ),
    )
    ..attachSection(
      codec.decode(
        'id: $idPdf\n'
        'title: Invoice\n'
        'created: ${t0.toIso8601String()}\n'
        'updated: ${t0.toIso8601String()}\n'
        'body_type: application/pdf\n'
        'body: ${base64.encode(utf8.encode('%PDF-1.7 tiny'))}\n',
      ),
    )
    ..attachSection(
      codec.decode(
        'id: $idLater\n'
        'title: From a later build\n'
        'created: ${t0.toIso8601String()}\n'
        'updated: ${t0.toIso8601String()}\n'
        'body_type: application/vnd.tom.webwork.timeline+yaml\n'
        'body:\n'
        '  zoom: 3\n'
        '  lanes: [a, b]\n'
        'future_key: kept\n',
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idBoard,
        headline: 'Board',
        type: WebworkBodyKind.kanban,
        created: t0,
        updated: t0,
        content: const {
          'columns': [
            {
              'name': 'Open',
              'match': {'type': 'todo', 'status': 'not-started'},
            },
            {
              'name': 'Pinned',
              'manual': true,
              'order': ['#i3', '#$idGrown'],
            },
          ],
        },
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idJournal,
        headline: 'Diary',
        type: WebworkBodyKind.journal,
        created: t0,
        updated: t0,
        content: const {
          'sort': 'newest-first',
          'members': [
            {r'$ref': 'webwork/x_akrs-y', 'order': '2026-12-15T09:00+01:00'},
          ],
        },
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idMindmap,
        headline: 'Ideas',
        type: WebworkBodyKind.mindmap,
        created: t0,
        updated: t0,
        content: const {
          'central': '#m1',
          'layout': {
            'm2': {'y': -40, 'x': 120},
            'm1': {'x': 0, 'y': 0, 'collapsed': true},
          },
        },
        children: [
          WebworkChild.inline(
            TomItem(
              id: 'm1',
              itemTypes: const [],
              status: TomTodoStatus.none,
              headline: 'Centre',
              created: t0,
              updated: t0,
            ),
          ),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idSmart,
        headline: 'Due this week',
        type: WebworkBodyKind.smartlist,
        created: t0,
        updated: t0,
        content: const {
          'sort': 'due',
          'filters': {
            'flagged': true,
            'types': ['todo'],
          },
          'match': {'status': 'not-started', 'due': 'this-week'},
        },
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idContacts,
        headline: 'People',
        type: WebworkBodyKind.contacts,
        created: t0,
        updated: t0,
        content: const {
          'contacts': [
            {'fn': 'Ada Lovelace', 'uid': 'urn:uuid:4b2a'},
          ],
        },
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idStamps,
        headline: 'A workspace todo that grew',
        type: WebworkBodyKind.md,
        created: t0,
        updated: t0,
        content: WebworkTextBody.of('Grown.\n'),
      ),
    )
    ..markClean();
  return doc;
}

void main() {
  group('(a) the record', () {
    test('WONEBF1-A1: the list fragment is the todo model\'s flat form, '
        'the MIME body type, the inline items and the slot between them', () {
      final fragment = codec.encode(document().sections[idList]!);
      expect(
        fragment,
        'id: $idList\n'
        'item_types: []\n'
        'title: Errands\n'
        'created: "2026-12-15T09:00:00Z"\n'
        'updated: "2026-12-15T10:30:00Z"\n'
        'body_type: "application/vnd.tom.webwork.list+yaml"\n'
        'body:\n'
        '  sort: due\n'
        'presentation:\n'
        '  colour: "#3A7BD5"\n'
        '  icon: cart\n'
        'children:\n'
        '  - id: i1\n'
        '    title: Buy stamps\n'
        '    description: |-\n'
        '      At the post office.\n'
        '      Bring the parcel.\n'
        '    status: not-started\n'
        '    priority: high\n'
        '    due: 2026-12-20\n'
        '    tags:\n'
        '      - errand\n'
        '    references:\n'
        '      - url: "https://example.org"\n'
        '    blocked_by:\n'
        '      - "#i2"\n'
        '    created: "2026-12-15T09:00:00Z"\n'
        '    updated: "2026-12-15T09:00:00Z"\n'
        '  - \$ref: "#$idGrown"\n'
        '  - id: i2\n'
        '    item_types: []\n'
        '    title: A note\n'
        '    created: "2026-12-15T09:00:00Z"\n'
        '    updated: "2026-12-15T09:00:00Z"\n'
        '  - id: i3\n'
        '    title: Pack\n'
        '    status: not-started\n'
        '    created: "2026-12-15T09:00:00Z"\n'
        '    updated: "2026-12-15T09:00:00Z"\n'
        '    children:\n'
        '      - id: i3a\n'
        '        title: Find a box\n'
        '        status: not-started\n'
        '        created: "2026-12-15T09:00:00Z"\n'
        '        updated: "2026-12-15T09:00:00Z"\n',
      );
    });

    test(
      'WONEBF1-A2: a section is no todo until its record says so — '
      '`item_types: []` and no `status`; a todo section writes its status',
      () {
        final doc = document();
        final notes = codec.toMap(doc.sections[idNotes]!);
        expect(notes.containsKey('status'), isFalse);
        expect(notes['item_types'], isEmpty);
        expect(doc.sections[idNotes]!.status, TomTodoStatus.none);
        expect(
          codec.decode(codec.encode(doc.sections[idNotes]!)).status,
          TomTodoStatus.none,
        );
        final grown = codec.toMap(doc.sections[idGrown]!);
        expect(grown.containsKey('item_types'), isFalse);
        expect(grown['status'], 'in-progress');
        expect(
          codec.decode(codec.encode(doc.sections[idGrown]!)).status,
          TomTodoStatus.inProgress,
        );
      },
    );

    test('WONEBF1-A3: the text bodies and the script source are block '
        'scalars, a one-line body is not', () {
      final doc = document();
      expect(
        codec.encode(doc.sections[idGrown]!),
        contains(
          'body_type: text/markdown\n'
          'body: |\n'
          '  # Trip\n'
          '  \n'
          '  Book the **train**.\n',
        ),
      );
      expect(
        codec.encode(doc.sections[idNotes]!),
        contains('body: One line\n'),
      );
      expect(
        codec.encode(doc.sections[idScript]!),
        contains('  source: |\n    void main() {}\n'),
      );
    });

    test('WONEBF1-A4: the vendor bodies keep their D1 §7 key order, open '
        'mappings sorted', () {
      final doc = document();
      expect(
        codec.encode(doc.sections[idMindmap]!),
        contains(
          'body:\n'
          '  central: "#m1"\n'
          '  layout:\n'
          '    m1:\n'
          '      x: 0\n'
          '      y: 0\n'
          '      collapsed: true\n'
          '    m2:\n'
          '      x: 120\n'
          '      y: -40\n',
        ),
      );
      expect(
        codec.encode(doc.sections[idSmart]!),
        contains(
          'body:\n'
          '  match:\n'
          '    due: this-week\n'
          '    status: not-started\n'
          '  filters:\n'
          '    types:\n'
          '      - todo\n'
          '    flagged: true\n'
          '  sort: due\n',
        ),
      );
      expect(
        codec.encode(doc.sections[idContacts]!),
        contains(
          '  contacts:\n    - uid: "urn:uuid:4b2a"\n      fn: Ada Lovelace\n',
        ),
      );
    });

    test('WONEBF1-A5: a kanban pin is written #<id> for an item as for a '
        'section; format 1\'s #<section>!<item> reads as the item', () {
      const boards = WebworkBoardCodec();
      final board = boards.boardFromContent({
        'columns': [
          {
            'name': 'Pinned',
            'manual': true,
            'order': ['#$idList!i1', '#$idGrown'],
          },
        ],
      });
      expect(
        (boards.contentFromBoard(board)['columns'] as List).single['order'],
        ['#i1', '#$idGrown'],
      );
    });
  });

  group('(b) round trips', () {
    test('WONEBF1-B1: every section\'s fragment survives decode and re-encode '
        'byte for byte', () {
      for (final section in document().sections.values) {
        final fragment = codec.encodeChecked(section);
        expect(
          codec.encode(codec.decode(fragment)),
          fragment,
          reason: section.headline,
        );
      }
    });

    test('WONEBF1-B2: a bundle and a KDBX container hold the same fragment '
        'for every section, and both read back to the same document', () async {
      final doc = document();
      final medium = TomMemoryBundleMedium();
      await bundles.save(doc.clone(), medium, now: t1);
      final fromBundle = await bundles.load(medium);
      final file = kdbx.create(doc.clone(), creds);
      final fromKdbx = kdbx.read(
        await kdbx.load(await kdbx.saveBytes(file), creds),
      );
      expect(fromBundle.formatVersion, '2.0');
      expect(fromKdbx.formatVersion, '2.0');
      for (final section in doc.sections.values) {
        final fragment = codec.encode(section);
        expect(
          codec.encode(fromBundle.sections[section.id]!),
          fragment,
          reason: 'bundle ${section.headline}',
        );
        expect(
          codec.encode(fromKdbx.sections[section.id]!),
          fragment,
          reason: 'kdbx ${section.headline}',
        );
      }
    });

    test('WONEBF1-B3: the KDBX part kind is `item`, and `password` for a '
        'password section', () {
      final doc = document()
        ..attachSection(
          WebworkSection(
            id: 'b1000000-0000-4000-8000-0000000000ff',
            headline: 'Bank',
            type: WebworkBodyKind.password,
            created: t0,
            updated: t0,
            content: WebworkPasswordFields(
              username: 'ada',
              password: TomProtectedValue.of('s3cret'),
            ).toContent(),
          ),
        );
      final file = kdbx.create(doc, creds);
      final kinds = {
        for (final entry in file.body.rootGroup.entries)
          WebworkKdbxStore.sectionIdOf(entry): entry
              .getString(WebworkKdbxStore.keyType)
              ?.getText(),
      };
      expect(kinds[idList], 'item');
      expect(kinds['b1000000-0000-4000-8000-0000000000ff'], 'password');
    });
  });

  group('(c) light items', () {
    test('WONEBF1-C1: the list codec reads the inline items, and storing a '
        'list keeps the slot after the item it followed', () {
      final doc = document();
      final list = doc.sections[idList]!;
      const lists = WebworkTodoCodec();
      final read = lists.listFromSection(list);
      expect([for (final i in read.items) i.id], ['i1', 'i2', 'i3']);
      lists.storeListInSection(
        list,
        WebworkTodoList(items: [read.items[0], read.items[2]]),
      );
      expect(
        [for (final c in doc.sections[idList]!.children) c.ref.sectionId],
        ['i1', idGrown, 'i3'],
      );
      expect(doc.sections[idList]!.children[1].isInline, isFalse);
    });

    test(
      'WONEBF1-C2: a light item with a body is a format error naming it',
      () {
        expect(
          () => codec.decode(
            'id: $idList\n'
            'title: L\n'
            'created: "2026-12-15T09:00:00Z"\n'
            'updated: "2026-12-15T09:00:00Z"\n'
            'body_type: application/vnd.tom.webwork.list+yaml\n'
            'children:\n'
            '  - id: x1\n'
            '    title: X\n'
            '    body_type: text/markdown\n',
          ),
          throwsA(
            isA<WebworkFormatException>().having(
              (e) => e.message,
              'message',
              contains('x1'),
            ),
          ),
        );
      },
    );

    test('WONEBF1-C3: a children entry with both \$ref and id is a format '
        'error', () {
      expect(
        () => codec.decode(
          'id: $idRoot\n'
          'headline: R\n'
          'created: "2026-12-15T09:00:00.000Z"\n'
          'updated: "2026-12-15T09:00:00.000Z"\n'
          'children:\n'
          '  - id: x1\n'
          '    \$ref: "#x2"\n',
        ),
        throwsA(isA<WebworkFormatException>()),
      );
    });

    test('WONEBF1-C4: an id named twice — inline and as a section — refuses '
        'the load, naming both places', () async {
      final doc = document();
      final medium = TomMemoryBundleMedium();
      await bundles.save(doc, medium, now: t1);
      final listFile = (await medium.listFiles()).firstWhere(
        (p) => p.startsWith('errands--'),
      );
      final text = await medium.readString(listFile);
      await medium.writeString(
        listFile,
        text.replaceFirst('  - id: i2\n', '  - id: $idNotes\n'),
      );
      await expectLater(
        bundles.load(medium),
        throwsA(
          isA<WebworkFormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('section $idNotes'), contains('inline in $idList')),
          ),
        ),
      );
    });

    test('WONEBF1-C5: setChildren refuses an inline item with the id of a '
        'section', () {
      final doc = document();
      expect(
        () => doc.setChildren(idRoot, [
          WebworkChild.inline(TomItem(id: idNotes, headline: 'clash')),
        ]),
        throwsArgumentError,
      );
    });
  });

  group('(d) foreign bodies', () {
    test('WONEBF1-D1: a registered type and a later vendor type load opaque '
        'and are written back byte for byte, unknown keys and all', () async {
      final doc = document();
      final pdf = doc.sections[idPdf]!;
      final later = doc.sections[idLater]!;
      expect(pdf.type, WebworkBodyKind.foreign);
      expect(pdf.bodyType, 'application/pdf');
      expect(later.bodyType, 'application/vnd.tom.webwork.timeline+yaml');
      final medium = TomMemoryBundleMedium();
      await bundles.save(doc, medium, now: t1);
      final back = await bundles.load(medium);
      expect(back.sections[idLater]!.opaqueFragment, later.opaqueFragment);
      expect(
        back.sections[idLater]!.opaqueFragment,
        contains('future_key: kept'),
      );
      expect(back.sections[idPdf]!.opaqueFragment, pdf.opaqueFragment);
    });
  });

  group('(e) ids that are not UUIDs', () {
    test('WONEBF1-E1: the file name\'s short id is the SHA-256\'s, the KDBX '
        'entry UUID the UUIDv5 with the id in webwork.id', () async {
      expect(
        webworkPartShortId(idStamps),
        tomSha256OfText(idStamps).substring(0, 8),
      );
      expect(webworkPartShortId(idRoot), 'b1000000');
      final file = kdbx.create(document(), creds);
      final entry = file.body.rootGroup.entries.firstWhere(
        (e) => WebworkKdbxStore.sectionIdOf(e) == idStamps,
      );
      expect(entry.getString(WebworkKdbxStore.keyId)?.getText(), idStamps);
      expect(WebworkKdbxStore.entryUuidOf(idStamps), isNot(idStamps));
      expect(
        WebworkKdbxStore.entryUuidOf(idStamps),
        WebworkKdbxStore.entryUuidOf(idStamps),
      );
      final root = file.body.rootGroup.entries.firstWhere(
        (e) => WebworkKdbxStore.sectionIdOf(e) == idRoot,
      );
      expect(root.getString(WebworkKdbxStore.keyId), isNull);
    });
  });

  group('(f) refusals', () {
    test('WONEBF1-F1: a format-1 bundle is refused, naming both versions — '
        '2.0 ships no migration from 1.x', () async {
      final medium = TomMemoryBundleMedium.fromText({
        'webwork.yaml':
            'webwork:\n'
            '  formatVersion: "1.0"\n'
            '  version: 1\n'
            '  root: $idRoot\n'
            '  sections:\n'
            '    $idRoot: r--b1000000.webwork.yaml\n',
        'r--b1000000.webwork.yaml':
            'id: $idRoot\n'
            'type: container\n'
            'headline: R\n'
            'created: "2026-12-15T09:00:00.000Z"\n'
            'updated: "2026-12-15T09:00:00.000Z"\n',
      });
      await expectLater(
        bundles.load(medium),
        throwsA(
          isA<WebworkFormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('1.0'), contains('2.0')),
          ),
        ),
      );
    });

    test('WONEBF1-F2: a key D1 §3.1 does not define is a format error', () {
      expect(
        () => codec.decode(
          'id: $idRoot\n'
          'headline: R\n'
          'created: "2026-12-15T09:00:00.000Z"\n'
          'updated: "2026-12-15T09:00:00.000Z"\n'
          'type: container\n',
        ),
        throwsA(isA<WebworkFormatException>()),
      );
    });
  });
}
