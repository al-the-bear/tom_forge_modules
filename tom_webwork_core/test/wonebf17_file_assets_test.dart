/// webwork 05a_woneb17 — a large file is a `{asset}` body (format spec §7.13):
/// the asset store's `file` kind, in both serializations, in the live set.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

const _idRoot = 'f1700000-0000-4000-8000-000000000001';
const _idFile = 'f1700000-0000-4000-8000-000000000002';
final _t0 = DateTime.utc(2026, 12, 16, 9);

Credentials get _key => Credentials(ProtectedValue.fromString('wonebf17'));

/// [length] bytes that are not one repeated value, so a mix-up shows.
Uint8List _bytes(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * 31 + 7) % 256]);

WebworkDocument _document() => WebworkDocument(rootId: _idRoot)
  ..attachSection(
    WebworkSection(
      id: _idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      created: _t0,
    ),
  )
  ..markClean();

final _large = _bytes(webworkFileAssetThresholdBytes + 1);

void main() {
  test('WONEBF17-1: a file above 1 MiB that is not text becomes an asset of '
      'kind file, named by an {asset} body; one at the threshold, or a text '
      'file, stays in the fragment', () {
    final document = _document();
    final big = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'scan.pdf',
      bytes: _large,
      parentId: _idRoot,
      now: _t0,
    );
    const codec = WebworkSectionCodec();
    final assetId = webworkFileAssetId(big)!;
    expect(codec.toMap(big)['body'], {'asset': assetId});
    expect(webworkFileBody(big)!.assetId, assetId);
    final asset = document.assets.assets[assetId]!;
    expect(asset.kind, webworkFileAssetKind);
    expect(asset.mime, 'application/pdf');
    expect(asset.extension, 'bin');
    expect(asset.loadedBytes, _large);
    expect(webworkReferencedAssetIds(document.sections.values), {assetId});

    final small = webworkAddFileSection(
      document,
      id: 'f1700000-0000-4000-8000-000000000003',
      fileName: 'exact.bin',
      bytes: _bytes(webworkFileAssetThresholdBytes),
    );
    expect(webworkFileAssetId(small), isNull);
    expect(
      webworkFileBody(small)!.bytes,
      hasLength(webworkFileAssetThresholdBytes),
    );

    final text = webworkAddFileSection(
      document,
      id: 'f1700000-0000-4000-8000-000000000004',
      fileName: 'big.csv',
      bytes: Uint8List.fromList(
        List.filled(webworkFileAssetThresholdBytes + 1, 0x61),
      ),
    );
    expect(codec.toMap(text)['body'], isA<String>());
    expect(document.assets.assets, hasLength(1));
  });

  test('WONEBF17-2: identical large files are one asset; one above the '
      'ceiling is refused before anything changes', () {
    final document = _document();
    final a = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'a.pdf',
      bytes: _large,
      parentId: _idRoot,
    );
    final b = webworkAddFileSection(
      document,
      id: 'f1700000-0000-4000-8000-000000000003',
      fileName: 'b.pdf',
      bytes: _large,
      parentId: _idRoot,
    );
    expect(webworkFileAssetId(a), webworkFileAssetId(b));
    expect(document.assets.assets, hasLength(1));

    final before = document.sections.length;
    expect(
      () => webworkAddFileSection(
        document,
        id: 'f1700000-0000-4000-8000-000000000005',
        fileName: 'huge.zip',
        bytes: _bytes(webworkFileAssetThresholdBytes + 10),
        parentId: _idRoot,
        ceiling: const TomObjectCeiling(
          configured: webworkFileAssetThresholdBytes + 5,
        ),
      ),
      throwsA(isA<TomObjectTooLargeException>()),
    );
    expect(document.sections.length, before);
    expect(document.assets.assets, hasLength(1));
  });

  test('WONEBF17-3: in a bundle the asset is a file under assets/ beside a '
      'small fragment, and a save and reload reads it back', () async {
    final document = _document();
    final section = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'scan.pdf',
      bytes: _large,
      parentId: _idRoot,
      now: _t0,
    );
    final assetId = webworkFileAssetId(section)!;
    final medium = TomMemoryBundleMedium();
    const bundles = WebworkBundleStore();
    await bundles.save(document, medium, now: _t0);
    expect(await medium.readBytes('assets/$assetId.bin'), _large);
    final fragments = [
      for (final path in await medium.listFiles())
        if (path.endsWith('.webwork.yaml') && !path.startsWith('.history'))
          path,
    ];
    for (final path in fragments) {
      expect(
        (await medium.readBytes(path)).length,
        lessThan(4096),
        reason: '$path holds no bytes of the file',
      );
    }

    final back = await bundles.load(medium);
    final asset = back.assets.assets[assetId]!;
    expect(asset.mime, 'application/pdf');
    expect(asset.kind, webworkFileAssetKind);
    expect(await asset.bytes(), _large);
    expect(webworkFileAssetId(back.sections[_idFile]!), assetId);

    // A second save keeps it: the {asset} body is in the live set.
    await bundles.save(back, medium, now: _t0);
    expect(await medium.exists('assets/$assetId.bin'), isTrue);
    expect(await medium.exists('.history/.assets/$assetId.bin'), isFalse);
  });

  test('WONEBF17-4: in a KDBX container the asset is a binary on the reserved '
      'entry, and a save and reload reads it back', () async {
    final document = _document();
    final section = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'scan.pdf',
      bytes: _large,
      parentId: _idRoot,
      now: _t0,
    );
    final assetId = webworkFileAssetId(section)!;
    final kdbx = WebworkKdbxStore();
    final file = kdbx.load(
      await kdbx.saveBytes(kdbx.create(document, _key)),
      _key,
    );
    final back = kdbx.read(await file);
    final asset = back.assets.assets[assetId]!;
    expect(asset.mime, 'application/pdf');
    expect(asset.kind, webworkFileAssetKind);
    expect(await asset.bytes(), _large);
    expect(webworkFileAssetId(back.sections[_idFile]!), assetId);
  });

  test('WONEBF17-5: removing the section retires the asset at the next save, '
      'and undoing the removal brings it back', () async {
    final document = _document();
    final history = WebworkUndoStack(document);
    addTearDown(history.dispose);
    final section = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'scan.pdf',
      bytes: _large,
      parentId: _idRoot,
    );
    final assetId = webworkFileAssetId(section)!;
    final medium = TomMemoryBundleMedium();
    const bundles = WebworkBundleStore();
    await bundles.save(document, medium, now: _t0);

    await history.undo();
    expect(document.sections.containsKey(_idFile), isFalse);
    await bundles.save(document, medium, now: _t0);
    expect(await medium.exists('assets/$assetId.bin'), isFalse);
    expect(await medium.exists('.history/.assets/$assetId.bin'), isTrue);

    await history.redo();
    await bundles.save(document, medium, now: _t0);
    expect(await medium.readBytes('assets/$assetId.bin'), _large);
  });
}
