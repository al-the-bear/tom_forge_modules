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
import 'package:tom_webwork_export/tom_webwork_export.dart';

const codec = WebworkRichTextCodec();
const html = WebworkHtmlEmitter();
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

String htmlOf(Map<String, Object?> content) =>
    html.emit(codec.project(content));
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

    test('WONEPRPC24-1: they survive into the HTML flavor [0918]', () {
      final out = htmlOf(content);
      expect(out, contains('<strong>bold</strong>'));
      expect(out, contains('<em>italic</em>'));
      expect(out, contains('<code>code</code>'));
      expect(out, contains('<a href="https://example.com/a">link</a>'));
      expect(out, contains('plain '));
    });
  });

  group('one nesting order, both flavors', () {
    test(
      'WONEPRPC24-4: a link wraps its styled label, code is innermost [0918]',
      () {
        final content = body([
          run('both', {
            'bold': true,
            'italic': true,
            'href': 'https://x.test/',
          }),
        ]);
        expect(
          htmlOf(content),
          contains(
            '<a href="https://x.test/"><strong><em>both</em></strong></a>',
          ),
        );
        expect(textOf(content), '[***both***](https://x.test/)');
      },
    );

    test(
      'WONEPRPC24-5: no mark goes inside a code span, in either flavor [0918]',
      () {
        // A code span's content is literal. `**x**` inside backticks is the
        // characters `**x**`, not bold — so rendering a mark there would be
        // rendering something the reader must assume is part of the code.
        final content = body([
          run('x', {'code': true, 'bold': true}),
        ]);
        expect(htmlOf(content), contains('<strong><code>x</code></strong>'));
        expect(textOf(content), '`x`');
      },
    );

    test(
      'WONEPRPC24-6: strikethrough is in both; underline and colors are HTML '
      'only [0918]',
      () {
        final content = body([
          run('struck', {'strikethrough': true}),
          run(' '),
          run('under', {'underline': true}),
          run(' '),
          run('red', {'font_color': '#ff0000', 'bg_color': '#ffff00'}),
        ]);
        final out = htmlOf(content);
        expect(out, contains('<s>struck</s>'));
        expect(out, contains('<u>under</u>'));
        expect(out, contains('color:#ff0000;background-color:#ffff00'));

        // Markdown has no spelling for underline or colour, so the mark is
        // dropped and the text kept — emitting `<u>` would be HTML leaking into
        // the flavor whose whole job is not to be HTML.
        expect(textOf(content), '~~struck~~ under red');
      },
    );
  });

  group('escaping and safety stay in the emitter', () {
    test('WONEPRPC24-7: span text is still escaped [0918]', () {
      final content = body([
        run('<script>', {'bold': true}),
      ]);
      expect(htmlOf(content), contains('<strong>&lt;script&gt;</strong>'));
      expect(htmlOf(content), isNot(contains('<script>')));
    });

    test('WONEPRPC24-8: an href is escaped as an attribute [0918]', () {
      final content = body([
        run('x', {'href': 'https://e.test/?a=1&b="2"'}),
      ]);
      expect(
        htmlOf(content),
        contains('<a href="https://e.test/?a=1&amp;b=&quot;2&quot;">x</a>'),
      );
    });

    test('WONEPRPC24-9: a `javascript:` href loses the link and keeps the text '
        '[0918]', () {
      // D5 §8's HTML is self-contained and carries no script. A `javascript:`
      // href *is* script, so emitting one would make that guarantee false in an
      // artifact a user mails to somebody else.
      final content = body([
        run('click me', {'href': 'javascript:alert(1)'}),
      ]);
      final out = htmlOf(content);
      expect(out, contains('click me'));
      expect(out, isNot(contains('<a ')));
      expect(out, isNot(contains('javascript:')));
      expect(WebworkHtmlEmitter.isSafeHref('data:text/html,x'), isFalse);
      expect(WebworkHtmlEmitter.isSafeHref('mailto:a@b.test'), isTrue);
      expect(WebworkHtmlEmitter.isSafeHref('#anchor'), isTrue);
      expect(WebworkHtmlEmitter.isSafeHref('../other.html'), isTrue);
    });
  });

  group('D6 §2.3 is a closed set that still preserves what it does not know', () {
    test(
      'WONEPRPC24-11: an unknown inline attribute is kept, not dropped [0918]',
      () {
        final content = body([
          run('x', {'bold': true, 'sparkle': 'rainbow'}),
        ]);
        final paragraph =
            codec.project(content).single as WebworkParagraphBlock;
        final span = paragraph.spans.single;
        expect(span.bold, isTrue);
        expect(span.extra, {'sparkle': 'rainbow'});
        // Unrenderable, but not lost: a later build can render it, and D6 §2.3
        // says unknown inline attributes are preserved verbatim.
        expect(htmlOf(content), contains('<strong>x</strong>'));
      },
    );

    test(
      'WONEPRPC24-12: adjacent identically marked runs merge (S20) [0918]',
      () {
        // A body edited one character at a time otherwise acquires a run per
        // keystroke, and every flavor emits a tag per run.
        final content = body([
          run('b', {'bold': true}),
          run('o', {'bold': true}),
          run('ld', {'bold': true}),
          run(' then plain'),
          run(''),
        ]);
        final paragraph =
            codec.project(content).single as WebworkParagraphBlock;
        expect(paragraph.spans, hasLength(2));
        expect(paragraph.spans.first.text, 'bold');
        expect(htmlOf(content), contains('<strong>bold</strong> then plain'));
      },
    );
  });

  group('the rest of the IR is untouched', () {
    test('WONEPRPC24-14: a heading and a list item carry runs too [0918]', () {
      final heading = body(
        [
          run('A '),
          run('bold', {'bold': true}),
          run(' heading'),
        ],
        type: 'heading',
        data: const {'level': 1},
      );
      expect(
        htmlOf(heading),
        contains('<h2>A <strong>bold</strong> heading</h2>'),
      );
      expect(textOf(heading), '## A **bold** heading');

      final item = body(
        [
          run('do ', {}),
          run('this', {'italic': true}),
        ],
        type: 'todo_list',
        data: const {'checked': true},
      );
      expect(htmlOf(item), contains('checked> do <em>this</em></li>'));
      expect(textOf(item), '- [x] do *this*');
    });

    test('WONEPRPC24-15: a code block is not rich [0918]', () {
      final content = body(
        [
          run('final x = 1;', {'bold': true}),
        ],
        type: 'code',
        data: const {'language': 'dart'},
      );
      final out = htmlOf(content);
      expect(out, contains('<pre><code class="language-dart">final x = 1;'));
      expect(out, isNot(contains('<strong>')));
      expect(textOf(content), '```dart\nfinal x = 1;\n```');
    });

    test('WONEPRPC24-17: a D6 §2.2 table becomes a table, not four loose lines '
        '[0918]', () {
      // Found while testing the spans: `table` had no case at all, so it fell
      // to `default` (which emits nothing for a node with no delta) and then
      // the children walk rendered every cell as a stray indented paragraph.
      final content = <String, Object?>{
        'format': webworkDocFormat,
        'blocks': [
          {
            'type': 'table',
            'data': const {'colsLen': 2, 'rowsLen': 2},
            'children': [
              for (final cell in const ['A1', 'B1', 'A2', 'B2'])
                {
                  'type': 'table_cell',
                  'children': [
                    {
                      'type': 'paragraph',
                      'data': {
                        'delta': [
                          {'insert': cell},
                        ],
                      },
                    },
                  ],
                },
            ],
          },
        ],
      };
      final blocks = codec.project(content);
      expect(blocks.single, isA<WebworkTableBlock>());
      expect((blocks.single as WebworkTableBlock).rows, [
        ['A1', 'B1'],
        ['A2', 'B2'],
      ]);
      expect(textOf(content), '| A1 | B1 |\n| A2 | B2 |');
      expect(htmlOf(content), contains('<td>A1</td><td>B1</td>'));
    });

    test('WONEPRPC24-19: a forced page break reaches the IR, which is the only '
        'reason the block exists [0918]', () {
      // D6 §2.2 declares `webwork_page_break` and D5 §8 promises to honour it,
      // but the projection had no case for it — so the one block whose entire
      // purpose is to reach the print backend never reached the IR.
      final content = <String, Object?>{
        'format': webworkDocFormat,
        'blocks': [
          {'type': 'webwork_page_break', 'data': const <String, Object?>{}},
        ],
      };
      expect(codec.project(content).single, isA<WebworkPageBreakBlock>());
      expect(htmlOf(content), contains('webwork-page-break'));
      // No plain-text spelling, deliberately — the block stays in the IR for
      // the backends that do honour it.
      expect(textOf(content), isEmpty);
    });

    test('WONEPRPC24-16: a projection that hands over a string gets one plain '
        'run [0918]', () {
      // The property that made this change cost every other type nothing.
      const paragraph = WebworkParagraphBlock('just text');
      expect(paragraph.spans, isEmpty);
      expect(paragraph.runs, hasLength(1));
      expect(paragraph.runs.single.text, 'just text');
      expect(
        paragraph.runs.single.sameMarks(const WebworkInlineSpan('')),
        isTrue,
      );
      expect(plain.emitText(const [paragraph]), 'just text');
      expect(html.emit(const [paragraph]), contains('<p>just text</p>'));
    });
  });
}
