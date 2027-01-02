/// woneqr44 — the D6 residuals the wave-1 conformance ledger (F7, F6 row 9)
/// left open, as far as they live in core.
///
/// - D6 §1 / D1 §2.2 (item 1): a section of a `type:` this build does not know
///   loads as an **opaque** section — [WebworkBodyKind.foreign], its
///   fragment kept verbatim — in a bundle and in a KDBX container, round-trips
///   byte-for-byte, prints as a placeholder, and is never edited or authored.
/// - D6 §2.3 / S20 (item 3): the stored delta is normalized on write through
///   the projection's one merge function.
/// - D6 §3.1 (item 4): an embed carries no children — the projection does not
///   walk them and the write normalization drops them; a malformed `ref` is a
///   placeholder rather than an exception (item 6).
/// - D6 §3.3 (item 7): writing a text body that lost an embed block removes its
///   child slot in the same undo group.
/// - D6 §5 (item 8, 9): an embed contributes its headline only, to plain text
///   and to search; heading blocks never reach the TOC.
///
/// The decision behind item 1 is recorded on [WebworkBodyKind.foreign] and
/// in D6 §1's woneqr44 amendment: an enum member, so every table keyed on the
/// type has to answer for it, holding the type name and the fragment in its
/// content, so every path that carries a section carries it.
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';
import 'support/texts.dart';

const idRoot = '44000000-0000-4000-8000-000000000001';
const idText = '44000000-0000-4000-8000-000000000002';
const idDiagram = '44000000-0000-4000-8000-000000000003';
const idOther = '44000000-0000-4000-8000-000000000004';
final t0 = DateTime.utc(2026, 10, 4, 9);

Credentials get key => Credentials(ProtectedValue.fromString('woneqr44'));

/// A later build's section, deliberately **not** in this build's canonical
/// form — a comment, a quoted scalar, a flow mapping, keys out of D1 §3.4
/// order, a field D1 §3.1 does not have — so that "byte-for-byte" is tested
/// rather than "re-emitted the same canonical text".
const diagramFragment =
    '# written by a build that knows diagrams\n'
    'id: $idDiagram\n'
    'body_type: application/vnd.example.diagram+yaml\n'
    'title: "Flow chart"\n'
    'updated: 2026-09-01T10:00:00.000Z\n'
    'created: 2026-09-01T10:00:00.000Z\n'
    'categories: [design]\n'
    'body:\n'
    '  nodes: [{shape: box, label: \'Start\'}, {shape: diamond}]\n'
    '  edges:   []\n'
    'layout: {direction: LR}\n';

WebworkSection textSection({
  String headline = 'Notes',
  List<Object?> blocks = const [],
  List<WebworkChild> children = const [],
}) => WebworkSection(
  id: idText,
  headline: headline,
  type: WebworkBodyKind.richtext,
  created: t0,
  updated: t0,
  content: {'format': webworkDocFormat, 'blocks': blocks},
  children: children,
);

WebworkDocument baseDocument() => WebworkDocument(rootId: idRoot)
  ..attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      created: t0,
      updated: t0,
      children: [
        WebworkChild(ref: WebworkRef(sectionId: idText)),
        WebworkChild(ref: WebworkRef(sectionId: idDiagram)),
      ],
    ),
  )
  ..attachSection(textSection())
  ..attachSection(
    WebworkSection(
      id: idDiagram,
      // The later build's headline, so the bundle's file name (D1 §5.2) is the
      // one that build would have chosen.
      headline: 'Flow chart',
      type: WebworkBodyKind.richtext,
      created: t0,
      updated: t0,
      content: const {'format': webworkDocFormat, 'blocks': []},
    ),
  )
  ..markClean();

/// A bundle whose [idDiagram] part is [diagramFragment], verbatim — what a
/// later build would have written.
Future<(TomMemoryBundleMedium, String)> bundleWithDiagram() async {
  const store = WebworkBundleStore();
  final medium = TomMemoryBundleMedium();
  await store.save(baseDocument(), medium, now: t0);
  final path = medium.files.keys.singleWhere(
    (p) =>
        !p.startsWith('.history') &&
        p != 'webwork.yaml' &&
        utf8.decode(medium.files[p]!).contains('id: $idDiagram'),
  );
  medium.files[path] = utf8.encode(diagramFragment);
  return (medium, path);
}

Map<String, Object?> paragraph(String id, List<Object?> delta) => {
  'id': id,
  'type': 'paragraph',
  'data': {'delta': delta},
};

Map<String, Object?> embed(String id, Object? ref, {List<Object?>? children}) =>
    {
      'id': id,
      'type': webworkEmbedBlockType,
      'data': {webworkEmbedRefKey: ref},
      'children': ?children,
    };

void main() {
  group('WONEQR44-1: an unknown section type loads opaque (D6 §1, D1 §2.2)', () {
    test(
      'WONEQR44-1-F: it is shown and never authored or edited [1004]',
      () async {
        final doc = await const WebworkBundleStore().load(
          (await bundleWithDiagram()).$1,
        );
        final opaque = doc.sections[idDiagram]!;

        // Never parsed into, never offered.
        expect(WebworkBodyKind.tryParse('unknown'), isNull);
        expect(
          WebworkBodyKind.authorable,
          isNot(contains(WebworkBodyKind.foreign)),
        );
        expect(
          WebworkBodyKind.authorable,
          hasLength(WebworkBodyKind.values.length - 1),
          reason: 'every kind but foreign',
        );
        expect(webworkAgentCreatableTypes, isNot(contains('unknown')));
        expect(webworkExtractionTargets(WebworkBodyKind.foreign), isEmpty);
        expect(
          webworkInlineRefusal(
            host: WebworkBodyKind.richtext,
            part: WebworkBodyKind.foreign,
          ),
          isNotNull,
        );
        expect(
          () => doc.createSection(id: idOther, type: WebworkBodyKind.foreign),
          throwsArgumentError,
        );

        // Never edited, and a refused edit leaves nothing behind.
        expect(
          () => doc.updateHeadline(idDiagram, 'Renamed'),
          throwsStateError,
        );
        expect(() => doc.updateContent(idDiagram, const {}), throwsStateError);
        expect(
          () => doc.updateType(idDiagram, WebworkBodyKind.richtext),
          throwsStateError,
        );
        expect(
          () => doc.updateType(idText, WebworkBodyKind.foreign),
          throwsStateError,
        );
        expect(doc.sections[idText]!.type, WebworkBodyKind.richtext);
        expect(opaque.opaqueFragment, diagramFragment);
        expect(doc.dirty, isFalse);

        // Shown: it prints as the placeholder, and search finds it by headline.
        final stream = WebworkSerializeVisitor().serialize(
          doc,
          idRoot,
          profile: const WebworkSerializeProfile(text: scriptsText),
        );
        final text = const WebworkPlainTextEmitter().emitText([
          for (final p in stream.pages) ...p.blocks,
        ]);
        expect(
          text,
          contains(
            '[unsupported section type "application/vnd.example.diagram+yaml"]',
          ),
        );
        expect(
          text,
          isNot(contains('diamond')),
          reason: 'the fragment is a later build\'s, never printed raw',
        );
        final search = WebworkSearch()..addDocument('mem:/doc', doc);
        expect(
          search
              .query(const WebworkSearchQuery(text: 'flow'))
              .map((e) => e.sectionId),
          [idDiagram],
        );

        // Moved and deleted like any section: the slots belong to others.
        doc.deleteSection(idDiagram);
        expect(doc.sections.containsKey(idDiagram), isFalse);
      },
    );
  });
}
