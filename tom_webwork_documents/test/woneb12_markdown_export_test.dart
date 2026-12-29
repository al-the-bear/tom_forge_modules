/// webwork 07_woneb12 — a text section as Markdown, the `.md` export of the
/// rich-text editor (`webworkMarkdownOfSection`), and the file name it is
/// offered under.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_documents/tom_webwork_documents.dart';

WebworkSection _text(String headline, List<Map<String, Object?>> blocks) =>
    WebworkSection(
      id: 'text',
      headline: headline,
      type: WebworkBodyKind.richtext,
      content: {'blocks': blocks},
    );

void main() {
  test('MDX-1: headings, paragraphs and lists are written as Markdown '
      '[1229]', () {
    final markdown = webworkMarkdownOfSection(
      _text('Harbour', [
        {
          'type': 'heading',
          'data': {
            'level': 1,
            'delta': [
              {'insert': 'Arrivals'},
            ],
          },
        },
        {
          'type': 'paragraph',
          'data': {
            'delta': [
              {'insert': 'Ships come in at '},
              {
                'insert': 'dawn',
                'attributes': {'bold': true},
              },
              {'insert': '.'},
            ],
          },
        },
        {
          'type': 'bulleted_list',
          'data': {
            'delta': [
              {'insert': 'cargo'},
            ],
          },
        },
      ]),
    );
    expect(markdown, contains('# Arrivals'));
    expect(markdown, contains('Ships come in at **dawn**.'));
    expect(markdown, contains('- cargo'));
  });

  test('MDX-2: a section that is no text is refused [1229]', () {
    expect(
      () => webworkMarkdownOfSection(
        WebworkSection(
          id: 's',
          headline: 'Stock',
          type: WebworkBodyKind.spreadsheet,
        ),
      ),
      throwsStateError,
    );
  });

  test('MDX-3: the file name is the headline with .md [1229]', () {
    expect(
      webworkMarkdownFileName(_text('Harbour log', const [])),
      'Harbour log.md',
    );
    expect(webworkMarkdownFileName(_text('notes.md', const [])), 'notes.md');
    expect(webworkMarkdownFileName(_text('a/b: c', const [])), 'a-b- c.md');
    expect(webworkMarkdownFileName(_text('  ', const [])), 'text.md');
  });
}
