/// swb1 — Validation experiment SP-FMT: dual serialization
/// (YAML bundle + KDBX container) over one `tom_webwork_core` model.
///
/// Covers the ten assertions of the SP-FMT validation experiment.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

// Fixed UUIDs so filenames / entry UUIDs are deterministic.
const idRoot = '7f3c9e21-1111-4a5b-8c6d-000000000001';
const idIntro = '7f3c9e21-2222-4a5b-8c6d-000000000002';
const idTasks = '7f3c9e21-3333-4a5b-8c6d-000000000003';
const idLogin = '7f3c9e21-4444-4a5b-8c6d-000000000004';
const idExtA = 'a91e0000-1111-4a5b-8c6d-00000000000a';
const idExtB = 'a91e0000-2222-4a5b-8c6d-00000000000b';
const idExtC = 'a91e0000-3333-4a5b-8c6d-00000000000c';

final t0 = DateTime.utc(2026, 7, 20, 12, 0, 0);

WebworkDocument sampleDoc({bool withPassword = false}) {
  final doc = WebworkDocument(rootId: idRoot);
  doc.attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkSectionType.container,
      categories: ['project-alpha', 'documentation'],
      created: t0,
      children: [
        WebworkChild(ref: WebworkRef(sectionId: idIntro)),
        WebworkChild(ref: WebworkRef(sectionId: idTasks)),
        if (withPassword) WebworkChild(ref: WebworkRef(sectionId: idLogin)),
        WebworkChild(
          ref: WebworkRef(
            documentLocator: '../library.webwork',
            sectionId: idExtA,
          ),
        ),
      ],
    ),
  );
  doc.attachSection(
    WebworkSection(
      id: idIntro,
      headline: 'Introduction',
      type: WebworkSectionType.text,
      created: t0,
      content: {
        'text': 'Hello **world**!\nSecond line: with colons & "quotes".',
      },
    ),
  );
  doc.attachSection(
    WebworkSection(
      id: idTasks,
      headline: 'Open Tasks',
      type: WebworkSectionType.todo,
      created: t0,
      content: {
        'items': [
          {'id': 't1', 'title': 'Write spec', 'status': 'completed'},
          {'id': 't2', 'title': 'Ship it', 'status': 'not-started'},
        ],
      },
    ),
  );
  if (withPassword) {
    doc.attachSection(
      WebworkSection(
        id: idLogin,
        headline: 'GitHub Login',
        type: WebworkSectionType.password,
        created: t0,
        content: {
          'username': 'al-the-bear',
          'password': TomProtectedValue.of('s3cret!'),
          'url': 'https://github.com/login',
        },
      ),
    );
  }
  return doc;
}

WebworkDocument externalLibraryDoc() {
  final doc = WebworkDocument(rootId: idExtA);
  doc.attachSection(
    WebworkSection(
      id: idExtA,
      headline: 'Shared Chapter',
      type: WebworkSectionType.container,
      created: t0,
      children: [
        WebworkChild(ref: WebworkRef(sectionId: idExtB)),
        WebworkChild(
          ref: WebworkRef(documentLocator: 'other2.webwork', sectionId: idExtC),
        ),
      ],
    ),
  );
  doc.attachSection(
    WebworkSection(
      id: idExtB,
      headline: 'Shared Detail',
      type: WebworkSectionType.text,
      created: t0,
      content: {'text': 'shared detail body'},
    ),
  );
  // idExtC exists only in yet another document ('other2.webwork') — it is
  // referenced externally from idExtA and must never be pulled in by
  // integration against '../library.webwork'.
  return doc;
}

Map<String, Object?> canonical(
  WebworkDocument doc, {
  WebworkSectionCodec codec = const WebworkSectionCodec(),
}) {
  final ids = doc.sections.keys.toList()..sort();
  return {
    'root': doc.rootId,
    'sections': {for (final id in ids) id: codec.toMap(doc.sections[id]!)},
  };
}

void main() async {
  const store = WebworkBundleStore();

  group('swb1 assertion 4 - extract to embedded section', () {
    test('SWB1-06: extracted part gets a stable id, an embedded \$ref marker, '
        'and survives save/load [0720]', () async {
      const extractedId = '7f3c9e21-5555-4a5b-8c6d-000000000005';
      final doc = sampleDoc();
      webworkExtractToEmbedded(
        doc: doc,
        hostId: idIntro,
        extracted: WebworkSection(
          id: extractedId,
          headline: 'Extracted Todo',
          type: WebworkSectionType.todo,
          created: t0,
          content: {
            'items': [
              {'id': 'x1', 'title': 'From the text', 'status': 'not-started'},
            ],
          },
        ),
      );
      final reloaded = await store.load(
        TomMemoryBundleMedium.fromZip(await _zip(store, doc)),
      );
      final host = reloaded.sections[idIntro]!;
      expect(host.children.single.ref.encode(), '#$extractedId');
      expect(host.children.single.embedded, isTrue);
      expect(reloaded.sections[extractedId]!.type, WebworkSectionType.todo);
      expect(reloaded.sections[extractedId]!.id, extractedId);
    });
  });

  group('swb1 assertion 8 - deep vs shallow reference integration', () {
    // The host sits one folder below the library, so a reference the
    // library writes relative to itself is a different string from the host.
    const hostLocator = '/docs/handbook/handbook.webwork';
    const libraryLocator = '/docs/library.webwork';
    WebworkOpenDocuments documents(WebworkDocument host) =>
        WebworkOpenDocuments({
          hostLocator: host,
          libraryLocator: externalLibraryDoc(),
        });

    test('SWB1-12: deep integration copies the transitive tree, rewrites '
        'refs to internal and re-relativizes third-document refs against the '
        'saving document [0720]', () {
      final host = sampleDoc();
      final result = webworkIntegrateReferences(
        host: host,
        integrations: const [
          WebworkIntegration(
            sourceLocator: libraryLocator,
            mode: WebworkIntegrationMode.deep,
          ),
        ],
        resolver: documents(host),
        hostEncrypted: false,
      );
      expect(result.integratedIds, [idExtA, idExtB]);
      expect(host.sections.containsKey(idExtA), isTrue);
      expect(host.sections.containsKey(idExtB), isTrue);
      // idExtC is only reachable via an external ref -> not part of the tree.
      expect(host.sections.containsKey(idExtC), isFalse);
      // Host ref rewritten <doc>#<uuid> -> #<uuid>.
      expect(
        host.sections[idRoot]!.children.map((c) => c.ref.encode()),
        contains('#$idExtA'),
      );
      // Copied internal refs stay internal; the library's `other2.webwork`
      // is /docs/other2.webwork, which the host reaches as ../other2.webwork.
      expect(
        host.sections[idExtA]!.children.map((c) => c.ref.encode()).toList(),
        ['#$idExtB', '../other2.webwork#$idExtC'],
      );
    });

    test('SWB1-13: shallow integration copies only direct targets and '
        'rewrites onward refs to external [0720]', () {
      final host = sampleDoc();
      final result = webworkIntegrateReferences(
        host: host,
        integrations: const [
          WebworkIntegration(
            sourceLocator: libraryLocator,
            mode: WebworkIntegrationMode.shallow,
          ),
        ],
        resolver: documents(host),
        hostEncrypted: false,
      );
      expect(result.integratedIds, [idExtA]);
      expect(host.sections.containsKey(idExtB), isFalse);
      expect(
        host.sections[idRoot]!.children.map((c) => c.ref.encode()),
        contains('#$idExtA'),
      );
      // Onward internal refs of the copied section became external refs,
      // written relative to the host.
      expect(
        host.sections[idExtA]!.children.map((c) => c.ref.encode()).toList(),
        ['../library.webwork#$idExtB', '../other2.webwork#$idExtC'],
      );
    });
  });
}

/// [doc] saved as a `.webwork.zip` by [store] — the ZIP flavour of the bundle.
Future<Uint8List> _zip(
  WebworkBundleStore store,
  WebworkDocument doc, {
  DateTime? now,
}) async {
  final medium = TomMemoryBundleMedium();
  await store.save(doc, medium, now: now);
  return medium.toZip();
}
