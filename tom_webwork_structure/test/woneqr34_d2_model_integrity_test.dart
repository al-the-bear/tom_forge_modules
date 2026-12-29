/// woneqr34 — D2 model integrity (items 1–6 of the todo).
///
/// 1. D2 §2.3: a failing operation leaves nothing behind; the root cannot be
///    deleted; an id cannot be attached twice; integrate checks the host
///    first; every operation leaves a document that saves and reloads.
/// 2. D2 §7 / §8.2: a merge edits the open document as one undoable `merge`
///    group, on the save path and the sync path alike.
/// 3. S8: the non-recording writes are confined, and the audit proves it.
/// 4. D2 §8.2: an undone rename says `metaChanged`; a no-op record says nothing.
/// 5. D2 §8.3: load-time structure problems are `WebworkFormatException`s that
///    name the container and the section; misuse of the API is an
///    `ArgumentError` or a `StateError`.
/// 6. D2 §2.2: tree paths are `(parent, index)` hops, so slots stay apart.
library;

import 'package:tom_core_sync/tom_core_sync.dart';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '34000001-0000-4000-8000-000000000001';
const idA = '3400000a-0000-4000-8000-00000000000a';
const idB = '3400000b-0000-4000-8000-00000000000b';
const idC = '3400000c-0000-4000-8000-00000000000c';
const idText = '340000d0-0000-4000-8000-0000000000d0';
const idTemplate = '340000e0-0000-4000-8000-0000000000e0';
const idExtracted = '340000f1-0000-4000-8000-0000000000f1';
const locator = 'mem:/woneqr34/doc.webwork';

/// Every id in this file differs in its first eight hex digits, which is what
/// a bundle names a section file by (D1 §5.2).

final t0 = DateTime.utc(2026, 10, 2, 9);

Map<String, Object?> paragraph(String id, String text) => {
  'id': id,
  'type': 'paragraph',
  'data': {
    'delta': [
      {'insert': text},
    ],
  },
};

WebworkSection container(
  String id,
  String headline, {
  List<String> children = const [],
  List<String> categories = const [],
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkBodyKind.container,
  categories: categories,
  created: t0,
  updated: t0,
  children: [
    for (final c in children) WebworkChild(ref: WebworkRef.section(c)),
  ],
);

WebworkSection textSection(String id, String headline) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkBodyKind.richtext,
  created: t0,
  updated: t0,
  content: {
    'format': webworkDocFormat,
    'blocks': [paragraph('p1', 'One'), paragraph('p2', 'Two')],
  },
);

/// Root → A → B, root → C; C is a text section.
WebworkDocument tree() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    container(idRoot, 'Root', children: [idA, idC]),
    container(idA, 'A', children: [idB]),
    container(idB, 'B'),
    textSection(idC, 'C'),
  ],
);

class Recorder implements WebworkMutationRecorder {
  @override
  void recordStoreEdit(WebworkStoreEdit edit) {}

  final recorded = <WebworkMutation>[];
  @override
  void record(WebworkMutation mutation) => recorded.add(mutation);

  @override
  void recordAnnotation(TomAnnotationEdit edit) =>
      throw UnsupportedError('no annotation is recorded in this test');

  @override
  Future<T> group<T>(ForgeText label, Future<T> Function() body) => body();
}

List<WebworkChangeEvent> observe(WebworkDocument doc) {
  final events = <WebworkChangeEvent>[];
  doc.changes.listen(events.add);
  return events;
}

const sectionCodec = WebworkSectionCodec();

/// The whole document as plain data, sections keyed by id.
Map<String, Object?> snapshot(WebworkDocument doc) => {
  'root': doc.rootId,
  for (final s in doc.sections.values) s.id: sectionCodec.toMap(s),
  'preferences': doc.preferences.toMap(),
  'conflicts': [for (final c in doc.conflicts) '${c.key}:${c.loser}'],
};

final kdbxKey = Credentials(ProtectedValue.fromString('woneqr34'));

/// Saves [doc] in both serializations and reads it back; returns the two
/// reloaded documents.
Future<List<WebworkDocument>> roundTrip(WebworkDocument doc) async {
  final medium = TomMemoryBundleMedium();
  await const WebworkBundleStore().save(doc, medium, now: t0);
  final fromBundle = await const WebworkBundleStore().load(
    medium,
    locator: locator,
  );
  final kdbx = WebworkKdbxStore();
  final file = await kdbx.load(
    await kdbx.saveBytes(kdbx.create(doc, kdbxKey)),
    kdbxKey,
  );
  final fromKdbx = kdbx.read(file, locator: locator);
  return [fromBundle, fromKdbx];
}

/// Asserts that [doc] saves and reloads to the same sections in both modes.
Future<void> expectSerializable(WebworkDocument doc, String after) async {
  for (final reloaded in await roundTrip(doc)) {
    expect(reloaded.rootId, doc.rootId, reason: after);
    expect(
      reloaded.sections.keys.toSet(),
      doc.sections.keys.toSet(),
      reason: after,
    );
    for (final s in doc.sections.values) {
      final back = sectionCodec.toMap(reloaded.sections[s.id]!)
        ..remove('updated')
        ..remove('created');
      final here = sectionCodec.toMap(s)
        ..remove('updated')
        ..remove('created');
      expect(back, here, reason: '$after: section ${s.id}');
    }
  }
}

void main() {
  // ── 1. D2 §2.3 operations run as groups ────────────────────────────────────

  group('item 1 — D2 §2.3 operations are whole or not at all', () {
    test('WONEQR34-7: webworkIntegrateReferences keeps a section the host '
        'already holds and never overwrites it [1002]', () {
      const other = 'mem:/woneqr34/other.webwork';
      const here = 'mem:/woneqr34/host.webwork';
      final external = WebworkDocument.of(
        rootId: idRoot,
        sections: [
          container(idRoot, 'Other root', children: [idB]),
          container(idB, 'Their B'),
        ],
      );
      final host = WebworkDocument.of(
        rootId: idA,
        sections: [
          WebworkSection(
            id: idA,
            headline: 'Host',
            type: WebworkBodyKind.container,
            created: t0,
            updated: t0,
            children: [
              const WebworkChild(
                ref: WebworkRef(documentLocator: other, sectionId: idC),
              ),
              const WebworkChild(
                ref: WebworkRef(documentLocator: other, sectionId: idB),
              ),
            ],
          ),
          container(idB, 'Our B'),
        ],
      );
      external.attachSection(container(idC, 'Their C'));
      final held = host.sections[idB];

      final result = webworkIntegrateReferences(
        host: host,
        integrations: const [
          WebworkIntegration(
            sourceLocator: other,
            mode: WebworkIntegrationMode.deep,
          ),
        ],
        resolver: WebworkOpenDocuments({here: host, other: external}),
        hostEncrypted: false,
      );
      expect(result.integratedIds, [idC]);
      expect(result.dedupedIds, [idB]);
      expect(identical(host.sections[idB], held), isTrue);
      expect(host.sections[idB]!.headline, 'Our B');
      // Same UUID, same section: the reference resolves to the host's copy.
      expect(host.sections[idA]!.children.map((c) => c.ref).toList(), [
        WebworkRef.section(idC),
        WebworkRef.section(idB),
      ]);
    });

    test('WONEQR34-8: every D2 §2.3 operation leaves a document that saves and '
        'reloads, in both serializations [1002]', () async {
      final doc = WebworkDocument.of(
        rootId: idRoot,
        sections: [
          container(idRoot, 'Root', children: [idA, idText]),
          container(idA, 'A', children: [idB]),
          container(idB, 'B'),
          textSection(idText, 'Notes'),
          container(idTemplate, 'Meeting template').clone(),
        ],
      );
      doc.updateTemplate(idTemplate, true);
      await expectSerializable(doc, 'updateTemplate');

      final steps = <String, void Function()>{
        'createSection': () => doc.createSection(
          id: idC,
          type: WebworkBodyKind.container,
          headline: 'C',
          parentId: idRoot,
        ),
        'insertChild': () =>
            doc.insertChild(idC, null, WebworkRef.section(idB)),
        'removeChild': () => doc.removeChild(idC, 0),
        'moveChild (one parent)': () => doc.moveChild(idRoot, 0, idRoot, 2),
        'moveChild (two parents)': () => doc.moveChild(idA, 0, idC, 0),
        'setChildren': () => doc.setChildren(idA, [
          const WebworkChild(ref: WebworkRef.section(idB), alias: 'Bee'),
        ]),
        'updateHeadline': () => doc.updateHeadline(idB, 'Renamed'),
        'updateCategories': () => doc.updateCategories(idB, ['docs', '+api']),
        'updateContent': () => doc.updateContent(idText, {
          'format': webworkDocFormat,
          'blocks': [
            paragraph('p1', 'One'),
            paragraph('p2', 'Two'),
            paragraph('p3', 'Three'),
          ],
        }),
        'updatePresentation': () => doc.updatePresentation(
          idB,
          const WebworkPresentation(slide: true, notes: 'n'),
        ),
        'updateType': () => doc.updateType(idC, WebworkBodyKind.richtext),
        'extractToSection': () => webworkExtractSelection(
          host: doc.sections[idText]!,
          selection: const WebworkBlockRange(0, 1),
          target: WebworkBodyKind.richtext,
          newSectionId: idExtracted,
          newId: () => 'x${doc.sections.length}',
        ),
        'inlineSection': () => webworkInlineEmbedded(
          host: doc.sections[idText]!,
          ref: const WebworkRef.section(idExtracted),
          newId: () => 'y${doc.sections.length}',
        ),
        'instantiateTemplate': () {
          var n = 0;
          webworkInstantiateTemplate(
            document: doc,
            templateId: idTemplate,
            parentId: idRoot,
            newId: () =>
                '341${(n++).toString().padLeft(5, '0')}-0000-4000-8000-000000000100',
            now: t0,
          );
        },
        'updatePreferences': () =>
            doc.updatePreferences('scripting', {'profile': 'none'}),
        'recordConflict': () => doc.recordConflict(
          TomConflictRecord<WebworkSection>(
            key: idB,
            retained: container(idB, 'Old B'),
          ),
        ),
        'resolveConflict': () => doc.resolveConflict(idB),
        'deleteSection': () => doc.deleteSection(idB),
        'attachSection': () => doc.attachSection(container(idB, 'B again')),
        'detachSection': () => doc.detachSection(idB),
      };
      for (final step in steps.entries) {
        step.value();
        await expectSerializable(doc, step.key);
      }
    });
  });

  // ── 2. a merge edits the open document ──────────────────────────────────

  // ── 3. S8: no public non-recording writes ───────────────────────────────

  // ── 4. D2 §8.2 events ──────────────────────────────────────────────────────

  // ── 5. D2 §8.3 error classes ───────────────────────────────────────────────

  // ── 6. D2 §2.2 tree paths ──────────────────────────────────────────────────
}
