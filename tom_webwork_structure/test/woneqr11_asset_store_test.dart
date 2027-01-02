/// woneqr11 — the D21 §3 content-addressed asset store, in both
/// serializations (format spec §5.6 / §6.6).
///
/// What the tests hold, in the order D21 states it: identity is the SHA-256 of
/// the bytes and identical bytes are one asset (§3.1); the bundle and the KDBX
/// container hold the same assets under the same ids and convert into each
/// other byte for byte (D21 §3.2); an asset lives while a live section names
/// it, is retired into the history area by a save and never inline, and comes
/// back from there when an undo names it again (D21 §3.3); a missing asset is a
/// placeholder and a corrupted one an error. Plus the `webwork_image` block's
/// one-of rule and the D5 §7 rule that the print IR carries a reference and
/// never bytes.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '0a000000-0000-4000-8000-000000000001';
const idText = '0a000000-0000-4000-8000-000000000002';
const idOther = '0a000000-0000-4000-8000-000000000003';
final t0 = DateTime.utc(2026, 10, 1, 9);
const ceiling = TomObjectCeiling(configured: tomDefaultObjectCeilingBytes);

Uint8List pngBytes([int seed = 1]) =>
    Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, seed, seed + 1]);

Credentials get key => Credentials(ProtectedValue.fromString('woneqr11-key'));

/// A `text` body holding one `webwork_image` block.
Map<String, Object?> imageBody({
  String? asset,
  String? url,
  String kind = 'bitmap',
}) => {
  'format': webworkDocFormat,
  'blocks': [
    {
      'type': WebworkBlockType.image.wire,
      'data': {'asset': ?asset, 'url': ?url, 'kind': kind, 'alt': 'diagram'},
    },
  ],
};

Map<String, Object?> get emptyBody => {
  'format': webworkDocFormat,
  'blocks': [],
};

/// A two-section document whose text section shows one ingested PNG.
(WebworkDocument, TomAsset) imageDoc({int seed = 1}) {
  final doc = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
        created: t0,
        children: [WebworkChild(ref: WebworkRef(sectionId: idText))],
      ),
    );
  final asset = doc.assets.ingest(
    pngBytes(seed),
    mime: 'image/png',
    ceiling: ceiling,
  );
  doc.attachSection(
    WebworkSection(
      id: idText,
      headline: 'Picture',
      type: WebworkBodyKind.richtext,
      created: t0,
      content: imageBody(asset: asset.id),
    ),
  );
  doc.markClean();
  return (doc, asset);
}

/// A KDBX container holding [doc], saved and reopened, so the next write is
/// the first modification — as in production (see woneprpb17's note).
Future<KdbxFile> sealed(WebworkKdbxStore store, WebworkDocument doc) async =>
    store.load(await store.saveBytes(store.create(doc, key)), key);

/// The D1 §6.6 reserved entry, found the way a reader must find it: by type.
KdbxEntry assetEntry(KdbxFile file) => file.body.rootGroup.entries.firstWhere(
  (e) =>
      e.getString(WebworkKdbxStore.keyType)?.getText() ==
      WebworkKdbxStore.assetsEntryType,
);

void main() {
  group('sections that move bring their bytes', () {
    test('WONEQR11-19: integrating a section from another document copies '
        'the asset it shows [1001]', () {
      final (library, asset) = imageDoc(seed: 5);
      final host = WebworkDocument(rootId: idOther)
        ..attachSection(
          WebworkSection(
            id: idOther,
            headline: 'Host',
            type: WebworkBodyKind.container,
            created: t0,
            children: [
              WebworkChild(
                ref: WebworkRef(
                  documentLocator: 'lib.webwork',
                  sectionId: idText,
                ),
              ),
            ],
          ),
        );
      webworkIntegrateReferences(
        host: host,
        integrations: const [
          WebworkIntegration(
            sourceLocator: 'lib.webwork',
            mode: WebworkIntegrationMode.shallow,
          ),
        ],
        resolver: WebworkOpenDocuments({'lib.webwork': library}),
        hostEncrypted: false,
      );
      expect(host.sections, contains(idText));
      expect(host.assets.assets, contains(asset.id));
    });
  });
}
