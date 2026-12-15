/// woneprpd13 — D5 §2's whole matrix, and §3's inline and reference.
///
/// Three properties carry the file. Every row of the matrix is either
/// performed or refused **with its reason**, and the test walks all of them
/// rather than the ones somebody thought of. Inline is the **inverse** of
/// extraction, so extract-then-inline returns the body it started from. And
/// each operation is one undo entry that leaves nothing behind.
library;

import 'package:tom_formula/tom_formula.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idHost = '11111111-1111-4111-8111-111111111111';
const idNew = '22222222-2222-4222-8222-222222222222';
const idOther = '33333333-3333-4333-8333-333333333333';

Map<String, Object?> paragraph(String id, String text) => {
  'id': id,
  'type': 'paragraph',
  'data': {
    'delta': [
      {'insert': text},
    ],
  },
};

Map<String, Object?> bodyOf(WebworkSectionType type) => switch (type) {
  WebworkSectionType.text => {
    'format': webworkDocFormat,
    'blocks': [
      paragraph('b1', 'Kickoff 2026-08-10'),
      paragraph('b2', 'Review 2026-08-17'),
      paragraph('b3', 'No date here'),
    ],
  },
  WebworkSectionType.spreadsheet => {
    'columns': [
      {'key': 'A', 'width': 80.0},
      {'key': 'B'},
      {'key': 'C'},
    ],
    'cells': {
      'A1': {'value': 'Rent'},
      'B1': {'value': 10},
      'A2': {'value': 'Food'},
      'B2': {'value': 20},
      'B3': {'formula': '=B1+B2'},
      'C1': {'formula': '=B1*2'},
      'C3': {'formula': '=SUM(B1:B2)+C1'},
    },
  },
  WebworkSectionType.todo => {
    'items': [
      {'id': 'i1', 'title': 'Write', 'status': 'not-started'},
      {'id': 'i2', 'title': 'Ship', 'status': 'completed', 'due': '2026-08-10'},
    ],
  },
  WebworkSectionType.calendar => {
    'appointments': [
      {
        'id': 'a1',
        'title': 'Standup',
        'allDay': true,
        'start': '2026-08-10',
        'end': '2026-08-10',
      },
      {
        'id': 'a2',
        'title': 'Offsite',
        'allDay': true,
        'start': '2026-08-12',
        'end': '2026-08-13',
        'location': 'Lisbon',
      },
    ],
  },
  WebworkSectionType.script => {
    'language': 'dart',
    'source':
        'int main() {\n'
        '  var a = 1;\n'
        '  var b = a + 1;\n'
        '  return b;\n'
        '}',
  },
  _ => const {},
};

WebworkSelection? selectionOf(WebworkSectionType type) => switch (type) {
  WebworkSectionType.text => const WebworkBlockRange(0, 2),
  WebworkSectionType.spreadsheet => WebworkCellRange(CellRect.parse('A1:B2')),
  WebworkSectionType.todo => const WebworkItemSelection(['i2']),
  WebworkSectionType.calendar => const WebworkAppointmentSelection(['a1']),
  WebworkSectionType.container => const WebworkChildRange(0, 1),
  WebworkSectionType.script => const WebworkLineRange(2, 2),
  _ => null,
};

WebworkDocument documentWith(
  WebworkSectionType type, {
  Map<String, Object?>? content,
}) {
  final document = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkSectionType.container,
        children: [const WebworkChild(ref: WebworkRef.section(idHost))],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idHost,
        headline: 'Host',
        type: type,
        content: content ?? bodyOf(type),
        children: type == WebworkSectionType.container
            ? [
                const WebworkChild(ref: WebworkRef.section(idOther)),
                const WebworkChild(
                  ref: WebworkRef.section(
                    '44444444-4444-4444-8444-444444444444',
                  ),
                  alias: 'Second',
                ),
              ]
            : null,
      ),
    );
  if (type == WebworkSectionType.container) {
    document
      ..attachSection(
        WebworkSection(
          id: idOther,
          headline: 'First child',
          type: WebworkSectionType.text,
        ),
      )
      ..attachSection(
        WebworkSection(
          id: '44444444-4444-4444-8444-444444444444',
          headline: 'Second child',
          type: WebworkSectionType.text,
        ),
      );
  }
  return document;
}

String Function() counter([String prefix = 'n']) {
  var next = 0;
  return () => '$prefix${next++}';
}

WebworkExtraction extract(
  WebworkDocument document,
  WebworkSectionType target, {
  WebworkSelection? selection,
}) {
  final host = document.sections[idHost]!;
  return webworkExtractSelection(
    host: host,
    selection: selection ?? selectionOf(host.type)!,
    target: target,
    newSectionId: idNew,
    newId: counter(),
  );
}

List<Map<Object?, Object?>> blocksOf(WebworkSection section) => [
  for (final block in section.content['blocks'] as List)
    block as Map<Object?, Object?>,
];

void main() {
  group('WONEPRPD13 — splicing (D33 §6.3)', () {
    test('WONEPRPD13-47: extracting a helper leaves a script that compiles as '
        'it did', () {
      final document = documentWith(WebworkSectionType.script);
      final host = document.sections[idHost]!;
      final before = host.content['source'];
      extract(document, WebworkSectionType.script);

      final spliced = webworkSpliceScript(host);
      expect(spliced.source, before);
      expect(spliced.origin(1), const WebworkSplicedLine(idHost, 1));
      expect(spliced.origin(2), const WebworkSplicedLine(idNew, 1));
      expect(spliced.origin(3), const WebworkSplicedLine(idNew, 2));
      expect(
        spliced.origin(4),
        const WebworkSplicedLine(idHost, 3),
        reason: 'the host lost a line: two left, one marker arrived',
      );
    });

    test('WONEPRPD13-48: a documentation embed is not spliced', () {
      final document = documentWith(WebworkSectionType.script);
      final host = document.sections[idHost]!;
      extract(document, WebworkSectionType.text);
      expect(webworkSpliceScript(host).source, host.content['source']);
    });

    test('WONEPRPD13-49: a splice cycle fails with the cycle named', () {
      final document = documentWith(
        WebworkSectionType.script,
        content: {'language': 'dart', 'source': '// webwork:embed #$idOther'},
      );
      document.attachSection(
        WebworkSection(
          id: idOther,
          headline: 'Helper',
          type: WebworkSectionType.script,
          content: {'language': 'dart', 'source': '// webwork:embed #$idHost'},
        ),
      );
      expect(
        () => webworkSpliceScript(document.sections[idHost]!),
        throwsA(
          isA<WebworkScriptSpliceRefused>().having((e) => e.cycle, 'cycle', [
            'Host',
            'Helper',
            'Host',
          ]),
        ),
      );
    });
  });
}
