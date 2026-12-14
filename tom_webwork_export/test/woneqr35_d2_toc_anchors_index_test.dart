/// woneqr35 — the D2 TOC, anchors and index audit.
///
/// 1. D2 §6: the TOC reads `child.embedded`, and every entry's heading is
///    rebased onto its host by `WebworkRebasedHeading`, the rule the serialize
///    visitor and the on-screen frame share. An embed carries its body and its
///    embeds, not its child sections.
/// 2. The children of a section reached through an external reference resolve
///    in that section's own document, never in the host's. The
///    `tocGenerators` setting is a roaming preference over the declared
///    generator kinds.
/// 3. D2 §4.2: an annotation outlives its section, in the store and through
///    the D11 merge; `webworkSectionHasBlock` is the one orphan answer, and a
///    dataset record is a unit by membership, not by having text.
/// 4. S5: the audit names its three instances, and the index answers the
///    effective category set of a section no document holds.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = 'a3500000-0000-4000-8000-000000000001';
const idHost = 'a3500000-0000-4000-8000-000000000002';
const idEmbed = 'a3500000-0000-4000-8000-000000000003';
const idEmbedChild = 'a3500000-0000-4000-8000-000000000004';
const idEmbedEmbed = 'a3500000-0000-4000-8000-000000000005';
const idSibling = 'a3500000-0000-4000-8000-000000000006';

const idExtRoot = 'a3500000-0000-4000-8000-000000000011';
const idExtPart = 'a3500000-0000-4000-8000-000000000012';
const idExtInner = 'a3500000-0000-4000-8000-000000000013';
const idExtGone = 'a3500000-0000-4000-8000-000000000014';

const extLocator = 'handbook.webwork';

WebworkSection text(
  String id,
  String headline, {
  List<WebworkChild>? children,
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkSectionType.text,
  children: children,
  content: {
    'format': webworkDocFormat,
    'blocks': [
      {
        'type': 'paragraph',
        'data': {
          'delta': [
            {'insert': 'body of $headline'},
          ],
        },
      },
    ],
  },
);

WebworkChild child(String id, {bool embedded = false, String? locator}) =>
    WebworkChild(
      ref: WebworkRef(documentLocator: locator, sectionId: id),
      embedded: embedded,
    );

/// Root → Host, which embeds Embed and has an ordinary child Sibling; Embed
/// has an ordinary child (not on the host's page) and an embed of its own.
WebworkDocument embeddingDocument() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkSectionType.container,
      children: [child(idHost)],
    ),
    text(
      idHost,
      'Host',
      children: [child(idSibling), child(idEmbed, embedded: true)],
    ),
    text(
      idEmbed,
      'Embedded',
      children: [child(idEmbedChild), child(idEmbedEmbed, embedded: true)],
    ),
    text(idEmbedChild, 'Child of the embed'),
    text(idEmbedEmbed, 'Embed in the embed'),
    text(idSibling, 'Sibling'),
  ],
);

/// [WebworkHeadingBlock] level, or `null` for a clamped (bold paragraph)
/// headline — what the serialize visitor drew for [headline].
({int? level, bool clamped})? printedHeadline(
  List<WebworkSerializedBlock> blocks,
  String headline,
) {
  for (final block in blocks) {
    switch (block) {
      case WebworkHeadingBlock(:final level, :final text) when text == headline:
        return (level: level, clamped: false);
      case WebworkParagraphBlock(:final text, :final strong)
          when strong && text == headline:
        return (level: null, clamped: true);
      case WebworkEmbedBlock(:final blocks):
        final inner = printedHeadline(blocks, headline);
        if (inner != null) return inner;
      default:
    }
  }
  return null;
}

List<WebworkSerializedBlock> printedBlocks(
  WebworkDocument document, {
  WebworkDocumentResolver? resolver,
}) => [
  for (final page
      in WebworkSerializeVisitor()
          .serialize(
            document,
            document.rootId,
            resolver: resolver ?? const WebworkNoExternalDocuments(),
          )
          .pages)
    ...page.blocks,
];

/// The host document holds a **decoy** under the external part's inner id,
/// and also the id the external part names but its own document lacks.
WebworkDocument hostDocument() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkSectionType.container,
      children: [child(idExtPart, locator: extLocator)],
    ),
    text(idExtInner, 'Decoy in the host'),
    text(idExtGone, 'Also only in the host'),
  ],
);

WebworkDocument externalDocument() => WebworkDocument.of(
  rootId: idExtRoot,
  sections: [
    WebworkSection(
      id: idExtRoot,
      headline: 'Handbook',
      type: WebworkSectionType.container,
      children: [child(idExtPart)],
    ),
    text(
      idExtPart,
      'External part',
      children: [child(idExtInner), child(idExtGone)],
    ),
    text(idExtInner, 'Inner part of the handbook'),
  ],
);

final t0 = DateTime.utc(2026, 10, 2, 9);

WebworkComment comment(String id, {String? blockId}) => WebworkComment(
  id: id,
  created: t0,
  author: 'alexis',
  body: 'remark $id',
  blockId: blockId,
);

WebworkAnnotatedTodo todo(String id) => WebworkAnnotatedTodo(
  todo: TomItem(id: id, headline: 'todo $id'),
  envelope: WebworkAnnotationEnvelope(
    created: t0,
    author: 'alexis',
    blockId: 'blk-1',
  ),
);

CalendarAppointment appointment(String id) => CalendarAppointment(
  id: id,
  title: 'call $id',
  start: DateTime.utc(2026, 10, 3, 14),
  end: DateTime.utc(2026, 10, 3, 15),
);

void main() {
  group('item 1 — embedded children in the TOC (D2 §6)', () {
    test('WONEQR35-1: an embedded slot is marked, and its headline is rebased '
        'under its host to the level print draws it at [1002]', () {
      final document = embeddingDocument();
      final toc = const WebworkTocVisitor().headlines(document);
      final byId = {for (final e in toc) e.sectionId: e};

      final host = byId[idHost]!;
      final embed = byId[idEmbed]!;
      expect(host.embedded, isFalse);
      expect(embed.embedded, isTrue);
      expect(embed.heading, WebworkRebasedHeading.under(host.heading.level, 1));
      expect(byId[idEmbedEmbed]!.embedded, isTrue);
      expect(
        byId[idEmbedEmbed]!.heading,
        WebworkRebasedHeading.under(embed.heading.level, 1),
      );

      // The rule print uses: the same level, entry for entry.
      final printed = printedBlocks(document);
      for (final entry in toc) {
        final drawn = printedHeadline(printed, entry.headline);
        expect(drawn, isNotNull, reason: entry.headline);
        expect(drawn!.level, entry.heading.level, reason: entry.headline);
      }
    });

    test('WONEQR35-2: an embed carries its embeds, not its child sections — '
        'the TOC lists what the page renders [1002]', () {
      final document = embeddingDocument();
      final headlines = [
        for (final e in const WebworkTocVisitor().headlines(document))
          e.headline,
      ];
      // List order of the host's slots; the embed's ordinary child is not on
      // the host's page, and print leaves it out too.
      expect(headlines, [
        'Root',
        'Host',
        'Sibling',
        'Embedded',
        'Embed in the embed',
      ]);
      expect(
        printedHeadline(printedBlocks(document), 'Child of the embed'),
        isNull,
      );
    });

    test('WONEQR35-3: a heading past level 6 is clamped in the TOC exactly '
        'where print turns it into a bold paragraph [1002]', () {
      // Root → 1 → 2 → 3 → 4 → 5 (a page) which embeds 6, which embeds 7.
      String id(int n) =>
          'a3500000-0000-4000-8000-0000000001${n.toString().padLeft(2, '0')}';
      final document = WebworkDocument.of(
        rootId: id(0),
        sections: [
          for (var n = 0; n < 6; n++)
            text(
              id(n),
              'Level ${n + 1}',
              children: [
                if (n < 5) child(id(n + 1)) else child(id(6), embedded: true),
              ],
            ),
          text(id(6), 'Level 7', children: [child(id(7), embedded: true)]),
          text(id(7), 'Level 8'),
        ],
      );
      final toc = const WebworkTocVisitor().headlines(document);
      final printed = printedBlocks(document);
      for (final entry in toc) {
        final drawn = printedHeadline(printed, entry.headline)!;
        expect(drawn.clamped, entry.heading.clamped, reason: entry.headline);
      }
      expect(toc.where((e) => e.heading.clamped).map((e) => e.headline), [
        'Level 7',
        'Level 8',
      ]);
      expect(toc.last.heading, WebworkRebasedHeading.at(8));
    });
  });

  group('item 2 — an external section\'s children resolve in its document', () {
    test('WONEQR35-4: an internal child of a section reached through an '
        'external reference resolves in that section\'s document, not in '
        'the host [1002]', () {
      final host = hostDocument();
      final resolver = WebworkOpenDocuments({
        'host.webwork': host,
        extLocator: externalDocument(),
      });
      final toc = const WebworkTocVisitor().headlines(host, resolver: resolver);
      final headlines = [for (final e in toc) e.headline];

      expect(headlines, contains('Inner part of the handbook'));
      expect(headlines, isNot(contains('Decoy in the host')));
      // The handbook does not hold this one; the host does, which is not
      // where the reference is written.
      final gone = toc.singleWhere((e) => e.sectionId == idExtGone);
      expect(gone.unresolved, isTrue);
      expect(headlines, isNot(contains('Also only in the host')));
    });

    test('WONEQR35-5: the paths of those entries hop through the external '
        'section [1002]', () {
      final host = hostDocument();
      final toc = const WebworkTocVisitor().headlines(
        host,
        resolver: WebworkOpenDocuments({extLocator: externalDocument()}),
      );
      final inner = toc.singleWhere((e) => e.sectionId == idExtInner);
      expect(inner.path.hops.map((h) => (h.parentId, h.index)), [
        (idRoot, 0),
        (idExtPart, 0),
      ]);
      expect(inner.depth, 2);
    });
  });

  group('the tocGenerators setting (D2 §6)', () {
    test('WONEQR35-8: the setting drives one walk; a declared-but-deferred '
        'kind yields nothing rather than failing [1002]', () {
      final document = embeddingDocument();
      expect(WebworkTocGeneratorKind.figures.shipped, isFalse);
      expect(WebworkTocGeneratorKind.citations.create(), isNull);

      final run = const WebworkTocVisitor().generate(
        document,
        WebworkRoamingPreferences.decode(
          'tocGenerators: [headlines, figures, citations]\n',
        ).canonicalTocGenerators,
      );
      expect(run.keys, [WebworkTocGeneratorKind.headlines]);
      expect(
        [
          for (final e in run[WebworkTocGeneratorKind.headlines]!)
            (e as WebworkTocEntry).sectionId,
        ],
        [
          for (final e in const WebworkTocVisitor().headlines(document))
            e.sectionId,
        ],
      );
      expect(const WebworkTocVisitor().generate(document, const []), isEmpty);
    });
  });
}
