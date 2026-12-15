/// The compiled form of the README's Example section: a document built with
/// W1, read and searched with W2.
library;

// ignore_for_file: avoid_print

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';

void main() {
  final document = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Handbook',
        type: WebworkBodyKind.richtext,
        content: {
          'format': webworkDocFormat,
          'blocks': [
            {
              'type': 'paragraph',
              'data': {
                'delta': [
                  {'insert': 'Every release is tagged.'},
                ],
              },
            },
          ],
        },
      ),
    );

  // What a reader is shown: the one walk, through one of its entry points.
  print(webworkRenderText(document: document, rootId: idRoot).text);
  // Every release is tagged.

  // The search index over the same document.
  final search = WebworkSearch()..addDocument('handbook.webwork', document);
  final hits = search.query(const WebworkSearchQuery(text: 'release'));
  print(hits.single.headline); // Handbook
}
