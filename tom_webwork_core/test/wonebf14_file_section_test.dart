/// webwork 05a_woneb14 — a file as an item (format spec §7.13): its MIME
/// type, the section it becomes, and the body read back.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _idRoot = 'f1400000-0000-4000-8000-0000000000a1';
const _idFile = 'f1400000-0000-4000-8000-0000000000a2';

WebworkDocument _document() => WebworkDocument(rootId: _idRoot)
  ..attachSection(
    WebworkSection(
      id: _idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
  )
  ..markClean();

void main() {
  test('WONEBF14-C1: the MIME type comes from the extension; an unknown one '
      'is application/octet-stream', () {
    expect(webworkMimeTypeOf('Report.PDF'), 'application/pdf');
    expect(webworkMimeTypeOf('notes.md'), 'text/markdown');
    expect(webworkMimeTypeOf('archive.xyz'), 'application/octet-stream');
    expect(webworkMimeTypeOf('README'), 'application/octet-stream');
    expect(webworkExtensionOf('image/png'), 'png');
  });

  test('WONEBF14-C2: a binary file becomes a foreign section whose body is '
      'base64 of its bytes, kept byte for byte through a save', () {
    final document = _document();
    final bytes = Uint8List.fromList([0, 1, 2, 250, 255]);
    final section = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'data.bin',
      bytes: bytes,
      parentId: _idRoot,
      author: 'ann',
    );
    expect(section.isOpaque, isTrue);
    expect(section.typeName, 'application/octet-stream');
    expect(section.headline, 'data.bin');
    expect(document.sections[_idRoot]!.children.single.ref.sectionId, _idFile);
    expect(webworkFileBody(section)!.bytes, bytes);
    const codec = WebworkSectionCodec();
    final again = codec.decode(codec.encode(section));
    expect(webworkFileBody(again)!.bytes, bytes);
    expect(codec.toMap(section)['body'], base64.encode(bytes));
  });

  test('WONEBF14-C3: a text file is held as its text with \\n line endings; '
      'Markdown becomes an md section; the add is one undo step', () {
    final document = _document();
    final history = WebworkUndoStack(document);
    addTearDown(history.dispose);
    final text = webworkAddFileSection(
      document,
      id: _idFile,
      fileName: 'list.csv',
      bytes: Uint8List.fromList(utf8.encode('a,b\r\n1,2\r\n')),
      parentId: _idRoot,
    );
    expect(text.typeName, 'text/csv');
    expect(utf8.decode(webworkFileBody(text)!.bytes!), 'a,b\n1,2\n');
    expect(history.undoCount, 1);
    final markdown = webworkAddFileSection(
      document,
      id: 'f1400000-0000-4000-8000-0000000000a3',
      fileName: 'read.md',
      bytes: Uint8List.fromList(utf8.encode('# Hi\n')),
    );
    expect(markdown.type, WebworkBodyKind.md);
    expect(webworkFileBody(markdown), isNull, reason: 'not a foreign body');
  });

  test('WONEBF14-C4: an {asset} body names its asset; a body that is no file '
      'is refused', () {
    const codec = WebworkSectionCodec();
    final asset = codec.decode(
      codec.emit({
        'id': _idFile,
        'headline': 'Big video',
        'body_type': 'video/mp4',
        'body': {'asset': 'abc123'},
      }),
    );
    final body = webworkFileBody(asset)!;
    expect(body.assetId, 'abc123');
    expect(body.bytes, isNull);
    final notBase64 = codec.decode(
      codec.emit({
        'id': _idFile,
        'headline': 'Broken',
        'body_type': 'application/pdf',
        'body': 'not base64!',
      }),
    );
    expect(() => webworkFileBody(notBase64), throwsFormatException);
  });
}
