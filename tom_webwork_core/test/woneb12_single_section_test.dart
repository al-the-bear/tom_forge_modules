/// webwork 07_woneb12 — a single-section document (the file of a content
/// editor's kind) and its one section.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

WebworkDocument _doc(List<WebworkChild> children, {String? also}) =>
    WebworkDocument.of(
      rootId: 'root',
      sections: [
        WebworkSection(
          id: 'root',
          headline: 'Stock',
          type: WebworkBodyKind.container,
          children: children,
        ),
        WebworkSection(
          id: 'sheet',
          headline: 'Stock',
          type: WebworkBodyKind.spreadsheet,
        ),
        WebworkSection(
          id: 'box',
          headline: 'Box',
          type: WebworkBodyKind.container,
        ),
        if (also != null)
          WebworkSection(id: also, headline: 'Notes', type: WebworkBodyKind.md),
      ],
    );

void main() {
  test('SS-1: the root holding one section is a single-section document of '
      'its kind [1229]', () {
    final section = webworkSingleSectionOf(_doc([WebworkChild.slot('sheet')]));
    expect(section?.id, 'sheet');
    expect(section?.type, WebworkBodyKind.spreadsheet);
  });

  test('SS-2: no child, two children, a container child or a reference to '
      'another document is not [1229]', () {
    expect(webworkSingleSectionOf(_doc(const [])), isNull);
    expect(
      webworkSingleSectionOf(
        _doc([WebworkChild.slot('sheet'), WebworkChild.slot('n')], also: 'n'),
      ),
      isNull,
    );
    expect(webworkSingleSectionOf(_doc([WebworkChild.slot('box')])), isNull);
    expect(
      webworkSingleSectionOf(
        _doc(const [
          WebworkChild(
            ref: WebworkRef(documentLocator: 'other.webwork', sectionId: 'x'),
          ),
        ]),
      ),
      isNull,
    );
  });
}
