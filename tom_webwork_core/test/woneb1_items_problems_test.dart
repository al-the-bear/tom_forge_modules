/// 07_woneb1 — Problems' Items source (D4 §2.11): beside a dependency on a
/// missing item and a dependency cycle (woneb7 P5), the fields that
/// contradict each other: a finished item that still rings.
///
/// - I1: a completed item with an unacknowledged reminder, and a cancelled
///   one with a `remind` rule's next reminder, are each a warning anchored on
///   their list;
/// - I2: an acknowledged reminder or an open item is no finding.
library;

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _locator = 'books/items.webwork';
const _idRoot = '00000000-0000-4000-8000-00000b710001';
const _idList = '00000000-0000-4000-8000-00000b710002';

WebworkDocument _document(List<TomItem> items) =>
    WebworkDocument(rootId: _idRoot)
      ..attachSection(
        WebworkSection(
          id: _idRoot,
          headline: 'Root',
          type: WebworkBodyKind.container,
          children: const [WebworkChild(ref: WebworkRef(sectionId: _idList))],
        ),
      )
      ..attachSection(
        WebworkSection(
          id: _idList,
          headline: 'Errands',
          type: WebworkBodyKind.list,
          children: webworkInlineItems(items),
        ),
      );

List<WebworkProblem> _items(WebworkDocument document) =>
    webworkDocumentProblems(
      locator: _locator,
      document: document,
    )[WebworkProblemSource.items]!;

void main() {
  test('I1: a finished item that still rings is a warning [1226]', () {
    final document = _document([
      TomItem(
        id: 'a',
        headline: 'Stamps',
        status: TomTodoStatus.completed,
        reminders: [TomItemReminder(at: '2026-12-28T09:00Z')],
      ),
      TomItem(
        id: 'b',
        headline: 'Bread',
        status: TomTodoStatus.cancelled,
        nextRemind: '2026-12-29T09:00Z',
      ),
    ]);
    expect(document.ringingWhenDone(), ['a', 'b']);
    final found = _items(document);
    expect(found, hasLength(2));
    for (final problem in found) {
      expect(problem.severity, WebworkProblemSeverity.warning);
      expect(problem.anchor.sectionId, _idList);
      expect(
        webworkUnresolvedText(problem.message),
        contains('ringingWhenDoneText'),
      );
    }
  });

  test('I2: an acknowledged reminder, or an open item, is no finding '
      '[1226]', () {
    final document = _document([
      TomItem(
        id: 'a',
        headline: 'Stamps',
        status: TomTodoStatus.completed,
        reminders: [
          TomItemReminder(
            at: '2026-12-28T09:00Z',
            acknowledged: '2026-12-28T09:05Z',
          ),
        ],
      ),
      TomItem(
        id: 'b',
        headline: 'Bread',
        reminders: [TomItemReminder(at: '2026-12-28T09:00Z')],
      ),
    ]);
    expect(document.ringingWhenDone(), isEmpty);
    expect(_items(document), isEmpty);
  });
}
