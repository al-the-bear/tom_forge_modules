/// woneqr13 — D26 §2's `WebworkBacklinkIndex` and §3's `alias` slot field.
///
/// The index is derived and never persisted, scoped to the open documents and
/// keyed by `(locator, sectionId)`; an edge into a document that is not open is
/// pending, never dropped; it converges from the D2 §8.2 stream under every
/// slot edit, undo included; a removed section keeps its incoming edges; cycles
/// are two ordinary edges. The alias rides every conversion byte for byte and
/// is omitted when absent.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const locA = 'mem:docs/a.webwork';
const locB = 'mem:docs/b.webwork';
const idRootA = 'e0000000-0000-4000-8000-00000000000a';
const idRootB = 'e0000000-0000-4000-8000-00000000000b';
const idNote = 'e0000000-0000-4000-8000-000000000001';
const idPlan = 'e0000000-0000-4000-8000-000000000002';
const idTarget = 'e0000000-0000-4000-8000-000000000003';
const idGone = 'e0000000-0000-4000-8000-0000000000ff';
final t0 = DateTime.utc(2026, 10, 1, 9);

WebworkSection section(
  String id,
  String headline, {
  WebworkSectionType type = WebworkSectionType.text,
  List<WebworkChild> children = const [],
}) => WebworkSection(
  id: id,
  headline: headline,
  type: type,
  created: t0,
  children: children,
  content: type == WebworkSectionType.text
      ? {'format': webworkDocFormat, 'blocks': []}
      : null,
);

/// A: root → note (aliased), plan (embedded), b's target (relative locator),
/// and a broken ref. The plan links back to the root, closing a cycle.
WebworkDocument docA() => WebworkDocument(rootId: idRootA)
  ..attachSection(
    section(
      idRootA,
      'A',
      type: WebworkSectionType.container,
      children: [
        WebworkChild(ref: WebworkRef.section(idNote), alias: 'the note'),
        WebworkChild(ref: WebworkRef.section(idPlan), embedded: true),
        WebworkChild(
          ref: WebworkRef(documentLocator: 'b.webwork', sectionId: idTarget),
        ),
        WebworkChild(ref: WebworkRef.section(idGone)),
      ],
    ),
  )
  ..attachSection(section(idNote, 'Note'))
  ..attachSection(
    section(
      idPlan,
      'Plan',
      type: WebworkSectionType.container,
      children: [WebworkChild(ref: WebworkRef.section(idRootA))],
    ),
  )
  ..markClean();

WebworkDocument docB() => WebworkDocument(rootId: idRootB)
  ..attachSection(
    section(
      idRootB,
      'B',
      type: WebworkSectionType.container,
      children: [WebworkChild(ref: WebworkRef.section(idTarget))],
    ),
  )
  ..attachSection(section(idTarget, 'Target'))
  ..markClean();

/// An index that follows [docs]' change streams, as a shell would.
WebworkBacklinkIndex followed(Map<String, WebworkDocument> docs) {
  final index = WebworkBacklinkIndex.build(documents: docs);
  for (final doc in docs.values) {
    doc.changes.listen((event) => index.applyEvent(event, doc));
  }
  return index;
}

void main() {
  group('§3 alias', () {
    test('WONEQR13-11: an alias survives integration and is never an '
        'identity — the target resolves by \$ref alone [1001]', () {
      final host = WebworkDocument(rootId: idRootA)
        ..attachSection(
          section(
            idRootA,
            'A',
            type: WebworkSectionType.container,
            children: [
              WebworkChild(
                ref: WebworkRef(documentLocator: locB, sectionId: idTarget),
                alias: 'the target',
              ),
            ],
          ),
        );
      webworkIntegrateReferences(
        host: host,
        integrations: const [
          WebworkIntegration(
            sourceLocator: locB,
            mode: WebworkIntegrationMode.shallow,
          ),
        ],
        resolver: WebworkOpenDocuments({locB: docB()}),
        hostEncrypted: false,
      );
      final slot = host.sections[idRootA]!.children.single;
      expect(slot.ref, WebworkRef.section(idTarget));
      expect(slot.alias, 'the target');
      expect(host.resolveRef(slot.ref)?.headline, 'Target');
    });
  });
}
