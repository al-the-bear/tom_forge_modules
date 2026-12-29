/// webwork 07_woneb24 — the document format is `tom_document_format`'s: the
/// core's codecs build on it, so a document the core writes is the one the
/// package reads, and the reverse, byte for byte.
///
/// - FMT-1: for a section of every body-bearing kind, the core's fragment is
///   the package's canonical record of the core's map, emitted by the
///   package;
/// - FMT-2: a single-section document the core writes as a bundle and as a
///   KDBX file is read by the package as a single-section document whose
///   parts are the core's fragments;
/// - FMT-3: a single-section document the package writes (bundle and KDBX)
///   is opened by the core, and saved again by the core unchanged byte for
///   byte;
/// - FMT-4: the core's names are the package's (body types, the manifest,
///   the KDBX layout).
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

final _at = DateTime.utc(2026, 12, 29, 10);

Credentials get _key => Credentials(ProtectedValue.fromString('woneb24'));

WebworkDocument _single(WebworkBodyKind kind, Map<String, Object?> content) =>
    WebworkDocument.of(
      rootId: 'root-1',
      sections: [
        WebworkSection(
          id: 'root-1',
          headline: 'Stock',
          type: WebworkBodyKind.container,
          children: [WebworkChild.slot('part-1')],
          created: _at,
          updated: _at,
        ),
        WebworkSection(
          id: 'part-1',
          headline: 'Part',
          type: kind,
          content: content,
          created: _at,
          updated: _at,
        ),
      ],
    );

/// A body of each kind, keys deliberately out of their canonical order.
final Map<WebworkBodyKind, Map<String, Object?>> _bodies = {
  WebworkBodyKind.spreadsheet: {
    'cells': {
      'B2': {'formula': '=A1*2'},
      'A1': {'value': 3},
    },
    'columns': [
      {'width': 120, 'key': 'A'},
    ],
  },
  WebworkBodyKind.kanban: {
    'columns': [
      {
        'match': {'status': 'open', 'priority': 'high'},
        'name': 'Open',
      },
    ],
    'sort': ['due'],
  },
  WebworkBodyKind.calendar: {
    'appointments': [
      {
        'start': '2026-12-30T09:00:00Z',
        'title': 'Review',
        'id': 'a1',
        'end': '2026-12-30T10:00:00Z',
      },
    ],
  },
  WebworkBodyKind.script: {
    'source': 'void main() {\r\n\tprint(1);  \r\n}\n\n',
    'language': 'dart',
  },
  WebworkBodyKind.richtext: {
    'blocks': [
      {'type': 'paragraph'},
    ],
    'format': 'appflowy',
  },
};

void main() {
  test('FMT-1: the core\'s fragment of every kind is the package\'s '
      'emission [1229]', () {
    const core = WebworkSectionCodec();
    const format = TomFragmentCodec();
    for (final MapEntry(key: kind, value: body) in _bodies.entries) {
      final section = _single(kind, body).sections['part-1']!;
      final fragment = core.encode(section);
      expect(
        fragment,
        format.emit(format.canonicalRecord(core.toMap(section))),
        reason: kind.name,
      );
      expect(
        format.emit(format.canonicalRecord(format.decodeMap(fragment))),
        fragment,
        reason: '${kind.name}: the package rewrites nothing',
      );
    }
  });

  test('FMT-2: the package reads the core\'s single-section documents '
      '[1229]', () async {
    for (final MapEntry(key: kind, value: body) in _bodies.entries) {
      final doc = _single(kind, body);
      const codec = WebworkSectionCodec();
      final expected = {
        for (final section in doc.sections.values)
          section.id: codec.encode(section),
      };

      final medium = TomMemoryBundleMedium();
      await WebworkBundleStore().save(doc, medium, now: _at);
      final parts = await const TomBundleDocumentFormat().read(medium);
      final single = TomSingleSectionDocument.of(parts)!;
      expect(single.sectionId, 'part-1');
      expect(single.bodyType, kind.bodyType);
      expect(parts.fragments, expected, reason: kind.name);

      final file = WebworkKdbxStore().create(_single(kind, body), _key);
      final fromKdbx = const TomKdbxDocumentFormat().read(file);
      expect(fromKdbx.fragments, expected, reason: '${kind.name} (KDBX)');
      expect(TomSingleSectionDocument.of(fromKdbx)!.title, 'Stock');
    }
  });

  test('FMT-3: the core opens what the package writes and saves it '
      'unchanged [1229]', () async {
    final written = TomSingleSectionDocument.create(
      rootId: 'root-1',
      sectionId: 'part-1',
      title: 'Stock',
      bodyType: TomDocumentBodyTypes.spreadsheet,
      body: _bodies[WebworkBodyKind.spreadsheet],
      now: _at,
    );

    final medium = TomMemoryBundleMedium();
    await const TomBundleDocumentFormat().write(
      medium,
      written.parts,
      now: _at,
    );
    final before = Map.of(medium.files);
    final doc = await WebworkBundleStore().load(medium);
    final section = webworkSingleSectionOf(doc)!;
    expect(section.type, WebworkBodyKind.spreadsheet);
    expect((section.content['cells']! as Map)['A1'], {'value': 3});
    // Re-saved by the core, every part is byte-identical: nothing to write
    // but the manifest's version.
    await WebworkBundleStore().save(doc, medium, now: _at);
    for (final path in before.keys) {
      if (path == TomBundleManifest.fileName) continue;
      expect(medium.files[path], before[path], reason: path);
    }
    expect(
      (await medium.listFiles()).where((p) => p.startsWith('.history/')),
      isEmpty,
    );

    final file = KdbxFormat().create(_key, 'webwork');
    const TomKdbxDocumentFormat().write(file, written.parts);
    final reopened = await KdbxFormat().read(await file.save(), _key);
    final fromKdbx = WebworkKdbxStore().read(reopened);
    expect(webworkSingleSectionOf(fromKdbx)!.type, WebworkBodyKind.spreadsheet);
    final content = {
      for (final entry in reopened.body.rootGroup.entries)
        WebworkKdbxStore.sectionIdOf(entry): entry
            .getString(WebworkKdbxStore.keyContent)
            ?.getText(),
    };
    WebworkKdbxStore().writeInto(fromKdbx, reopened);
    for (final entry in reopened.body.rootGroup.entries) {
      final id = WebworkKdbxStore.sectionIdOf(entry);
      if (!content.containsKey(id)) continue;
      expect(
        entry.getString(WebworkKdbxStore.keyContent)?.getText(),
        content[id],
        reason: id,
      );
      expect(entry.history, isEmpty, reason: '$id: not rewritten');
    }
  });

  test('FMT-4: the core\'s names are the package\'s [1229]', () {
    expect(WebworkBodyTypes.spreadsheet, TomDocumentBodyTypes.spreadsheet);
    expect(WebworkBodyTypes.contacts, TomDocumentBodyTypes.contacts);
    expect(WebworkBundleStore.manifestFileName, TomBundleManifest.fileName);
    expect(WebworkBundleStore.historyDirName, TomBundleManifest.historyDirName);
    expect(WebworkKdbxStore.keyContent, TomKdbxDocumentLayout.keyContent);
    expect(
      WebworkKdbxStore.entryUuidOf('date-code-id'),
      TomKdbxDocumentLayout.entryUuidOf('date-code-id'),
    );
    expect(
      webworkSectionFileName('part-1', 'Stock List'),
      tomDocumentPartFileName('part-1', 'Stock List'),
    );
    expect(WebworkDocument.currentFormatVersion, tomDocumentFormatVersion);
  });
}
