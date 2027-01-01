/// woneprpc24 — inline formatting survives from a text body into both D5 §7
/// flavors.
///
/// `WebworkRichTextCodec` concatenated each block's delta runs into one string,
/// so bold, italic, code and links were gone *before* the IR existed. Nothing
/// downstream could have recovered them: the clipboard, print, PDF, HTML
/// export, D22 slides and the D23 office backends all consume this one stream,
/// which is the intended design and therefore also why the loss was fleet-wide
/// rather than local.
///
/// Two properties hold this file together. **`text` is still the plain
/// concatenation**, which is what let every other projection stay untouched and
/// what keeps the woneprpb7 equality assertions and the D2 §5.2 extractors
/// exactly as they were. And **one nesting order serves both flavors**, so the
/// HTML and the Markdown cannot come to disagree about which mark wraps which.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const codec = WebworkRichTextCodec();
const plain = WebworkPlainTextEmitter();

/// A `text` body of one paragraph with the given delta ops.
Map<String, Object?> body(
  List<Map<String, Object?>> delta, {
  String type = 'paragraph',
  Map<String, Object?> data = const {},
}) => {
  'format': webworkDocFormat,
  'blocks': [
    {
      'type': type,
      'data': {...data, 'delta': delta},
    },
  ],
};

Map<String, Object?> run(String text, [Map<String, Object?>? attributes]) => {
  'insert': text,
  'attributes': ?attributes,
};

String textOf(Map<String, Object?> content) =>
    plain.emitText(codec.project(content));

void main() {
  group('the four marks the feature is named for', () {
    final content = body([
      run('plain '),
      run('bold', {'bold': true}),
      run(' '),
      run('italic', {'italic': true}),
      run(' '),
      run('code', {'code': true}),
      run(' '),
      run('link', {'href': 'https://example.com/a'}),
    ]);

    test('WONEPRPC24-2: and into the Markdown flavor [0918]', () {
      expect(
        textOf(content),
        'plain **bold** *italic* `code` [link](https://example.com/a)',
      );
    });

    test(
      'WONEPRPC24-3: `text` is still the plain concatenation, so nothing else '
      'had to change [0918]',
      () {
        final blocks = codec.project(content);
        final paragraph = blocks.single as WebworkParagraphBlock;
        // The property every other projection, the woneprpb7 equality group and
        // the D2 §5.2 extractors rest on.
        expect(paragraph.text, 'plain bold italic code link');
        // Eight runs, not four: the single spaces between the marked phrases are
        // plain runs of their own and are not adjacent to each other, so S20's
        // merging has nothing to join them to.
        expect(paragraph.spans, hasLength(8));
      },
    );
  });

  group('escaping and safety stay in the emitter', () {
    test('WONEPRPC24-10: a code span containing backticks is still valid '
        'CommonMark [0918]', () {
      final content = body([
        run('a `b` c', {'code': true}),
      ]);
      // One backtick longer than the longest run inside — CommonMark's own
      // rule. Without it the span ends at the first inner backtick.
      expect(textOf(content), '``a `b` c``');

      final edge = body([
        run('`x`', {'code': true}),
      ]);
      // Padded, because content that begins or ends with a backtick would
      // otherwise merge with the fence.
      expect(textOf(edge), '`` `x` ``');
    });
  });

  group(
    'D6 §2.3 is a closed set that still preserves what it does not know',
    () {
      test('WONEPRPC24-13: runs differing only in an unknown attribute do not '
          'merge [0918]', () {
        final content = body([
          run('a', {'sparkle': 1}),
          run('b', {'sparkle': 2}),
        ]);
        final paragraph =
            codec.project(content).single as WebworkParagraphBlock;
        expect(paragraph.spans, hasLength(2));
      });
    },
  );

  group('the rest of the IR is untouched', () {
    test(
      'WONEPRPC24-18: explicit cell positions win over document order [0918]',
      () {
        final content = <String, Object?>{
          'format': webworkDocFormat,
          'blocks': [
            {
              'type': 'table',
              'data': const {'colsLen': 2},
              'children': [
                for (final cell in const [('B2', 1, 1), ('A1', 0, 0)])
                  {
                    'type': 'table_cell',
                    'data': {
                      'rowPosition': cell.$2,
                      'colPosition': cell.$3,
                      'delta': [
                        {'insert': cell.$1},
                      ],
                    },
                  },
              ],
            },
          ],
        };
        // Document order would have produced `| B2 | A1 |`.
        expect((codec.project(content).single as WebworkTableBlock).rows, [
          ['A1', ''],
          ['', 'B2'],
        ]);
      },
    );
  });
}
