/// woneprpd27 — a table cell's inline formatting reaches both flavors.
///
/// `WebworkTableBlock` was the one text-carrying block of the D5 §7 stream
/// whose payload was strings, so a D6 §2.2 `table` lost in its cells what
/// every paragraph around it kept. It now carries runs per cell, on the terms
/// the other three blocks do: a plain constructor that stays `const` and costs
/// a projection of *values* nothing, and a `.rich` factory for the one
/// projection whose cells are prose.
///
/// The second half is what a cell may not contain. A Markdown table row is one
/// line and a `|` ends a cell, so the plain-text flavor escapes the pipe and
/// folds the line break — for every table, whichever projection built it.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const codec = WebworkRichTextCodec();
const plain = WebworkPlainTextEmitter();

Map<String, Object?> run(String text, [Map<String, Object?>? attributes]) => {
  'insert': text,
  'attributes': ?attributes,
};

/// A `text` body holding one table. Each cell is a list of paragraphs, each
/// paragraph a delta — the editor's dialect.
Map<String, Object?> table(List<List<List<List<Map<String, Object?>>>>> rows) =>
    {
      'format': webworkDocFormat,
      'blocks': [
        {
          'type': 'table',
          'data': {'colsLen': rows.first.length, 'rowsLen': rows.length},
          'children': [
            for (var r = 0; r < rows.length; r++)
              for (var c = 0; c < rows[r].length; c++)
                {
                  'type': 'table_cell',
                  'data': {'rowPosition': r, 'colPosition': c},
                  'children': [
                    for (final paragraph in rows[r][c])
                      {
                        'type': 'paragraph',
                        'data': {'delta': paragraph},
                      },
                  ],
                },
          ],
        },
      ],
    };

/// A table of one-paragraph cells.
Map<String, Object?> simple(List<List<List<Map<String, Object?>>>> rows) =>
    table([
      for (final row in rows)
        [
          for (final cell in row) [cell],
        ],
    ]);

WebworkTableBlock blockOf(Map<String, Object?> content) =>
    codec.project(content).single as WebworkTableBlock;

String textOf(Map<String, Object?> content) =>
    plain.emitText(codec.project(content));

WebworkSection section(WebworkSectionType type, Map<String, Object?> content) =>
    WebworkSection(
      id: '7f3c9e21-1111-4a5b-8c6d-000000000001',
      headline: 'Figures',
      type: type,
      created: DateTime.utc(2026, 9, 29),
      modified: DateTime.utc(2026, 9, 29),
      content: content,
    );

void main() {
  group('a cell keeps its formatting', () {
    final content = simple([
      [
        [
          run('Name', {'bold': true}),
        ],
        [run('Source')],
      ],
      [
        [
          run('see '),
          run('the '),
          run('docs', {'href': 'https://e.test/d'}),
        ],
        [
          run('a'),
          run('b', {'italic': true}),
          run('c', {'code': true}),
          run('d', {'strikethrough': true}),
        ],
      ],
    ]);

    test('WONEPRPD27-02: …and into the plain-text flavor, through the span '
        'renderer every other block uses [0929]', () {
      expect(
        textOf(content),
        '| **Name** | Source |\n'
        '| see the [docs](https://e.test/d) | a*b*`c`~~d~~ |',
      );
    });

    test('WONEPRPD27-03: `rows` is still the words — the concatenation of each '
        'cell\'s runs, which is what extraction and search read [0929]', () {
      final block = blockOf(content);
      expect(block.rows, [
        ['Name', 'Source'],
        ['see the docs', 'abcd'],
      ]);
      expect(
        webworkSerializedBlockText(block),
        'Name Source see the docs abcd',
      );
      expect(block.runsAt(0, 0).single.bold, isTrue);
      expect(block.runsAt(1, 0).last.href, 'https://e.test/d');
    });
  });

  group('what a Markdown cell may not contain', () {
    test('WONEPRPD27-10: …including inside a code span and a link target, '
        'because a row is split on pipes before its inline content is read '
        '[0929]', () {
      final content = simple([
        [
          [
            run('a|b', {'code': true}),
          ],
          [
            run('x', {'href': 'https://e.test/?q=1|2'}),
          ],
        ],
      ]);
      expect(textOf(content), r'| `a\|b` | [x](https://e.test/?q=1\|2) |');
    });

    test('WONEPRPD27-12: every row of a table has the same number of cells '
        'whatever its cells hold [0929]', () {
      final lines = textOf(
        simple([
          [
            [run('a|b|c')],
            [run('d\ne')],
          ],
          [
            [run('f')],
            [run('|')],
          ],
        ]),
      ).split('\n');
      // Unescaped pipes: two at the ends, one between the two cells.
      int separators(String line) =>
          RegExp(r'(?<!\\)\|').allMatches(line).length;
      expect(lines.map(separators), [3, 3]);
    });
  });

  group('the projections of values are unchanged', () {
    test('WONEPRPD27-14: a dataset still projects plain cells under a header '
        '[0929]', () {
      final blocks = const WebworkDatasetCodec().project(
        WebworkDataset.fromSection(
          section(WebworkSectionType.dataset, {
            'schema': [
              {'name': 'title', 'type': 'text'},
              {'name': 'count', 'type': 'number'},
            ],
            'records': [
              {
                'id': '00000000-0000-4000-8000-0000000000e1',
                'title': 'Alpha',
                'count': 3,
              },
            ],
          }),
        ),
        headline: 'Figures',
      );
      final block = blocks.single as WebworkTableBlock;
      expect(block.cells, isEmpty);
      expect(block.hasHeader, isTrue);
      expect(
        plain.emitText(blocks),
        '| title | count |\n| --- | --- |\n| Alpha | 3 |',
      );
    });

    test('WONEPRPD27-16: text → spreadsheet extraction still takes the words '
        'of a formatted cell [0929]', () {
      final block = blockOf(
        simple([
          [
            [
              run('Bold', {'bold': true}),
            ],
            [
              run('link', {'href': 'https://e.test'}),
            ],
          ],
        ]),
      );
      expect(block.rows.single, ['Bold', 'link']);
    });
  });
}
