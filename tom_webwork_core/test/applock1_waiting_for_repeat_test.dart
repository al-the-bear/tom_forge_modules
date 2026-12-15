/// applock1 — the shared todo model 2.0's seventh status, `waiting-for-repeat`
/// (D8 §2.1 amendment applock1): a repeated todo that was done and waits for
/// its next repetition.
///
///  (a) A list item carries it and the three repeat fields, and the item
///      record round-trips them like every other field of the shared model.
///  (b) It is an open status: not in the done group, counted by
///      `due: overdue`, and matched by the board `status:` facet.
///  (c) A VTODO projects it to NEEDS-ACTION, as `blocked` and
///      `decision-needed` do.
library;

import 'package:test/test.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _todoCodec = WebworkTodoCodec();
final _today = DateTime.utc(2026, 11, 12);

const _repeated = {
  'id': 'water',
  'title': 'Water the plants',
  'status': 'waiting-for-repeat',
  'repeat': {
    'rule': 'weekly',
    'weekdays': ['mon', 'thu'],
  },
  'next_repeat': '2026-11-16T08:00Z',
  'repeat_count': 3,
};

void main() {
  test('APPLOCK1-1: a list item carries the status and the repeat fields, '
      'and the item record round-trips them like every other field', () {
    final list = _todoCodec.listFromChildren(webworkInlineItems([_repeated]));
    final item = list.items.single;
    expect(item.status, TomTodoStatus.waitingForRepeat);
    expect(item.isRepeated, isTrue);
    expect(item.repeatCount, 3);

    final section = WebworkSection(
      id: '0a000000-0000-4000-8000-000000000001',
      headline: 'Chores',
      type: WebworkBodyKind.list,
      children: _todoCodec.childrenFromList(list),
      created: _today,
    );
    const codec = WebworkSectionCodec();
    final written = (codec.toMap(section)['children']! as List).single as Map;
    final planning = written['planning'] as Map;
    expect(planning['status'], 'waiting-for-repeat');
    expect(planning['next_repeat'], '2026-11-16T08:00Z');
    expect(planning['repeat_count'], 3);
    expect(
      _todoCodec
          .listFromSection(codec.decode(codec.encode(section)))
          .items
          .single
          .toMap(),
      item.toMap(),
    );
  });

  test('APPLOCK1-2: it is an open status — not done, and counted by '
      '`due: overdue`', () {
    expect(TomItem.fromMap(_repeated).isDone, isFalse);
    final query = webworkMatchCondition(
      dueKeyword: MatchDateKeyword.overdue,
    ).lower(today: _today);
    final statusTerm = query.terms.singleWhere(
      (t) => t.key == WebworkMatchKey.status,
    );
    expect(
      (statusTerm.predicate as TomAnyOf).values,
      contains('waiting-for-repeat'),
    );
  });

  test('APPLOCK1-3: the board status facet reads it under its wire name', () {
    const codec = WebworkBoardCodec();
    final board = codec.boardFromContent({
      'columns': [
        {
          'name': 'Comes back',
          'match': {'status': 'waiting-for-repeat'},
        },
      ],
    });
    expect(codec.contentFromBoard(board), {
      'columns': [
        {
          'name': 'Comes back',
          'match': {'status': 'waiting-for-repeat'},
        },
      ],
    });
  });

  test('APPLOCK1-4: a VTODO carries it as NEEDS-ACTION, which imports back '
      'as not-started', () {
    const codec = WebworkICalendarCodec();
    final ics = codec.encode(
      todos: [WebworkICalTodo(todo: TomItem.fromMap(_repeated))],
    );
    expect(ics, contains('STATUS:NEEDS-ACTION'));
    expect(
      codec.decode(ics).todos.single.todo.status,
      TomTodoStatus.notStarted,
    );
  });
}
