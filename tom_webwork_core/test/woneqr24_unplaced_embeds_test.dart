/// woneqr24 item 3 — which embedded slots a body leaves for the frame to draw.
///
/// D5 §1.1 keeps an extraction visually neutral, and three bodies keep it
/// themselves: a text body at its `webwork_embed` block, a sheet in its
/// section cell, a script at its `//` marker (D33 §6.3). Every other body has
/// no place for a reference, so its embedded slots are drawn after it. The
/// question is answered in core so the frame and the tab ask it once.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const idA = 'e2400000-0000-4000-8000-00000000000a';
const idB = 'e2400000-0000-4000-8000-00000000000b';

const a = WebworkChild(ref: WebworkRef(sectionId: idA), embedded: true);
const b = WebworkChild(ref: WebworkRef(sectionId: idB), embedded: true);

WebworkSection section(
  WebworkBodyKind type,
  Map<String, Object?> content, {
  List<WebworkChild> children = const [a, b],
}) =>
    WebworkSection(
      id: 'e2400000-0000-4000-8000-000000000001',
      headline: 'Host',
      type: type,
      content: content,
      children: children,
    );

List<String> unplaced(WebworkSection s) =>
    [for (final c in webworkUnplacedEmbeds(s)) c.ref.sectionId];

void main() {
  test('WONEQR24-C1: a body with no place for a reference leaves every '
      'embedded slot to the frame, in slot order [1002]', () {
    for (final type in [
      WebworkBodyKind.list,
      WebworkBodyKind.calendar,
      WebworkBodyKind.container,
      WebworkBodyKind.kanban,
    ]) {
      expect(unplaced(section(type, const {})), [idA, idB],
          reason: type.name);
    }
  });

  test('WONEQR24-C2: a text body places the slot its embed block names, and '
      'only that one [1002]', () {
    final s = section(WebworkBodyKind.richtext, {
      'blocks': [
        {
          'id': 'blk',
          'type': webworkEmbedBlockType,
          'data': {webworkEmbedRefKey: '#$idA'},
        },
      ],
    });
    expect(unplaced(s), [idB]);
  });

  test('WONEQR24-C3: a sheet places a section cell, a script its marker '
      '[1002]', () {
    expect(
      unplaced(section(WebworkBodyKind.spreadsheet, {
        'cells': {
          'A1': {r'$ref': '#$idB'},
        },
      })),
      [idA],
    );
    expect(
      unplaced(section(WebworkBodyKind.script, {
        'language': 'dart',
        'source': 'void main() {\n'
            '${webworkScriptEmbedMarkerLine(WebworkRef.section(idA), indent: '  ')}\n'
            '}\n',
      })),
      [idB],
    );
  });

  test('WONEQR24-C4: an ordinary child is traversal, not an embed [1002]',
      () {
    final s = section(
      WebworkBodyKind.list,
      const {},
      children: const [WebworkChild(ref: WebworkRef(sectionId: idA)), b],
    );
    expect(unplaced(s), [idB]);
  });
}
