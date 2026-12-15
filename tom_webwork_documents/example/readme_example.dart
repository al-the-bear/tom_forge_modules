/// The compiled form of the `## Example` section in `../README.md`.
///
/// Every `dart` fence in that section appears here verbatim, and
/// `tom_webwork_core`'s `wonecodeprpb4_package_readme_test.dart` fails if it
/// stops doing so — a snippet that is only displayed has not been shown to
/// compile.
library;

// ignore_for_file: avoid_print

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_documents/tom_webwork_documents.dart';

void main() {
  const codec = WebworkBlocksCodec();

  // A text section — YAML on disk, the editor's block JSON in memory,
  // converted losslessly in both directions.
  final section = WebworkSection(
    id: '22222222-2222-4222-8222-222222222222',
    headline: 'Note',
    type: WebworkBodyKind.richtext,
    content: {
      'format': 'appflowy-doc/1',
      'blocks': [
        {
          'type': 'paragraph',
          'id': 'b1',
          'data': {
            'delta': [
              {'insert': 'Hello '},
              {
                'insert': 'Webwork',
                'attributes': {'bold': true},
              },
            ],
          },
        },
      ],
    },
  );

  final document = codec.documentFromSection(section);
  print(document.root.children.first.type); // paragraph
  print(document.root.children.first.id); // b1 — the block keeps its id
}
