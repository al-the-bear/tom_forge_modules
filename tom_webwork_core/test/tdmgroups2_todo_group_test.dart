/// tdmgroups2 — the shared todo model 3.0's status `group` and the field
/// `comprised_of` (a todo group: no work itself, its members listed).
///
///  (a) A C3 item carries both, and the body codec round-trips them like every
///      other field of the shared model.
///  (b) A group is no open work: not in the done group, not in the index's
///      open set, never `due: overdue`.
///  (c) A VTODO projects it to NEEDS-ACTION, as the other statuses RFC 5545
///      has no form for.
library;

import 'package:test/test.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _todoCodec = WebworkTodoCodec();
final _today = DateTime.utc(2026, 11, 17);

const _group = {
  'id': 'release',
  'title': 'The release',
  'status': 'group',
  'comprised_of': ['build', 'publish'],
};

void main() {
  test('TDMGROUPS2-1: a list item round-trips the status and comprised_of '
      'through the item record', () {
    final list = _todoCodec.listFromChildren(webworkInlineItems([_group]));
    final item = list.items.single;
    expect(item.status, TomTodoStatus.group);
    expect(item.isGroup, isTrue);
    expect(item.comprisedOf, ['build', 'publish']);

    final section = WebworkSection(
      id: '0b000000-0000-4000-8000-000000000001',
      headline: 'Plan',
      type: WebworkBodyKind.list,
      children: _todoCodec.childrenFromList(list),
      created: _today,
    );
    const codec = WebworkSectionCodec();
    final written = (codec.toMap(section)['children']! as List).single as Map;
    expect((written['planning'] as Map)['status'], 'group');
    expect((written['dependencies'] as Map)['comprised_of'], [
      'build',
      'publish',
    ]);
    expect(
      _todoCodec
          .listFromSection(codec.decode(codec.encode(section)))
          .items
          .single
          .toMap(),
      item.toMap(),
    );
  });

  test('TDMGROUPS2-2: a group is no open work — not done, and never '
      '`due: overdue`', () {
    expect(TomItem.fromMap(_group).isDone, isFalse);
    final query = webworkMatchCondition(
      dueKeyword: MatchDateKeyword.overdue,
    ).lower(today: _today);
    final statusTerm = query.terms.singleWhere(
      (t) => t.key == WebworkMatchKey.status,
    );
    final open = (statusTerm.predicate as TomAnyOf).values;
    expect(open, isNot(contains('group')));
    expect(
      open,
      containsAll(['not-started', 'in-progress', 'waiting-for-repeat']),
    );
  });

  test('TDMGROUPS2-3: a VTODO carries it as NEEDS-ACTION', () {
    const codec = WebworkICalendarCodec();
    final ics = codec.encode(
      todos: [WebworkICalTodo(todo: TomItem.fromMap(_group))],
    );
    expect(ics, contains('STATUS:NEEDS-ACTION'));
  });
}
