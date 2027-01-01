/// 07_woneb11: an office or PDF file section's bytes replaced by an editor's
/// save (D1 §7.13): stored as a new file is (asset above the threshold, base64
/// below), one undoable write, everything else of the section kept; the same
/// bytes change nothing.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _idRoot = 'f1100000-0000-4000-8000-0000000000a1';
const _idFile = 'f1100000-0000-4000-8000-0000000000a2';

WebworkDocument _document() => WebworkDocument(rootId: _idRoot)
  ..attachSection(
    WebworkSection(
      id: _idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
  );

Uint8List _bytes(int length, int seed) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * seed) % 256]);

void main() {
  test('WONEB11-1: small bytes stay base64, large ones become an asset; one '
      'undo step each; the same bytes change nothing [1227]', () async {
    final document = _document();
    final history = WebworkUndoStack(document);
    addTearDown(history.dispose);
    final section = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'letter.docx',
      bytes: _bytes(40, 3),
      parentId: _idRoot,
    );
    final added = history.undoCount;
    expect(webworkReplaceFileBytes(section, _bytes(40, 3)), isNull);

    final small = _bytes(60, 7);
    expect(webworkReplaceFileBytes(section, small), isNotNull);
    final afterSmall = document.sections[_idFile]!;
    expect(webworkFileBody(afterSmall)!.bytes, small);
    expect(afterSmall.headline, 'letter.docx');
    expect(
      afterSmall.typeName,
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
    expect(history.undoCount, added + 1);

    final large = _bytes(webworkFileAssetThresholdBytes + 10, 5);
    expect(webworkReplaceFileBytes(afterSmall, large), isNotNull);
    final afterLarge = document.sections[_idFile]!;
    final assetId = webworkFileBody(afterLarge)!.assetId;
    expect(assetId, isNotNull);
    expect(document.assets.assets.containsKey(assetId), isTrue);
    expect(webworkReplaceFileBytes(afterLarge, large), isNull, reason: 'same');

    await history.undo();
    expect(webworkFileBody(document.sections[_idFile]!)!.bytes, small);
  });

  test('WONEB11-2: a section that is no file is not replaced [1227]', () {
    final document = _document();
    expect(
      webworkReplaceFileBytes(document.sections[_idRoot]!, _bytes(3, 1)),
      isNull,
    );
  });
}
