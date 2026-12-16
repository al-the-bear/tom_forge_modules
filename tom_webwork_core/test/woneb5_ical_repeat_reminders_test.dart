/// 05a_woneb5: an item's repetition and reminders in iCalendar (D9 §6.3,
/// amended by 03a_woneb12) — a Webwork copy gets the item back exactly, and
/// another program reads the standard properties: `RRULE`, `DTSTART`, a
/// floating timed `DUE`, `VALARM`s and the `X-WEBWORK-*` properties.
library;

import 'package:test/test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

const _codec = WebworkICalendarCodec();

/// A repeated item between repetitions, with every kind of reminder.
TomItem _watering() => TomItem.fromMap({
  'id': 'water',
  'title': 'Water the plants',
  'status': 'waiting-for-repeat',
  'priority': 'high',
  'flag': true,
  'start': '2026-12-01',
  'due': '2026-12-04',
  'reminders': [
    {'before': 'P1D', 'time': '09:00'},
    {
      'at': '2026-12-18T07:30+01:00',
      'acknowledged': '2026-12-18T07:31+01:00',
      'snoozed_until': '2026-12-18T07:41+01:00',
    },
  ],
  'repeat': {
    'rule': 'monthly',
    'working_day': 'first',
    'time': '08:00',
    'count': 10,
  },
  'next_repeat': '2027-01-01T08:00+01:00',
  'repeat_count': 3,
  'remind': {'rule': 'daily', 'time': '07:30'},
  'notes': 'Ferns first.',
});

/// A rule an RRULE cannot state.
TomItem _rotate() => TomItem.fromMap({
  'id': 'rotate',
  'title': 'Rotate the backup disk',
  'due': '2026-12-20',
  'repeat': {'rule': 'after', 'every': 2, 'unit': 'weeks'},
});

List<String> _lines(String ics) {
  final out = <String>[];
  for (final line in ics.split('\r\n')) {
    if (line.startsWith(' ') && out.isNotEmpty) {
      out.add(out.removeLast() + line.substring(1));
    } else if (line.isNotEmpty) {
      out.add(line);
    }
  }
  return out;
}

/// [ics] with Webwork's private copy of the fields taken out: what another
/// program reads.
String _withoutFields(String ics) => [
  for (final line in _lines(ics))
    if (!line.startsWith('X-WEBWORK-FIELDS')) line,
].join('\r\n');

void main() {
  final exported = _codec.encode(
    todos: [
      WebworkICalTodo(todo: _watering()),
      WebworkICalTodo(todo: _rotate()),
    ],
  );
  final lines = _lines(exported);

  test('WONEB5-1: a repeated item with reminders exports and re-imports '
      'between Webwork copies with its repetition and reminders whole', () {
    final back = _codec.decode(exported);
    expect(back.writtenByWebwork, isTrue);
    expect(back.warnings, isEmpty);
    final byId = {for (final t in back.todos) t.todo.id: t.todo};
    // Between repetitions the item comes back as its next repetition: open
    // (NEEDS-ACTION reads as not-started, D8 §2.1) and due at next_repeat.
    expect(byId['water']!.toMap(), {
      ...(_watering().toMap()..remove('next_repeat')),
      'status': 'not-started',
      'due': '2027-01-01',
    });
    expect(byId['rotate']!.toMap(), _rotate().toMap());
  });

  test('WONEB5-1-B: an open repeated item round-trips exactly', () {
    final open = TomItem.fromMap({
      ...(_watering().toMap()..remove('next_repeat')),
      'status': 'not-started',
    });
    final back = _codec.decode(
      _codec.encode(todos: [WebworkICalTodo(todo: open)]),
    );
    expect(back.todos.single.todo.toMap(), open.toMap());
  });

  test('WONEB5-2: between repetitions it is NEEDS-ACTION at next_repeat with '
      'COUNT reduced, the repetitions done as X-WEBWORK-REPEAT-COUNT', () {
    expect(lines, contains('STATUS:NEEDS-ACTION'));
    expect(lines, contains('DTSTART:20270101T080000'));
    expect(lines, contains('DUE:20270101T080000'));
    expect(
      lines,
      contains('RRULE:FREQ=MONTHLY;COUNT=7;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=1'),
    );
    expect(lines, contains('X-WEBWORK-REPEAT-COUNT:3'));
    expect(lines, contains('X-WEBWORK-START:20261201'));
    expect(lines, contains('X-WEBWORK-FLAG:TRUE'));
    expect(lines, contains(r'X-WEBWORK-REMIND:rule=daily\;time=07:30'));
  });

  test('WONEB5-3: the reminders are VALARMs — relative to DUE, at an instant '
      'with its offset kept, acknowledged and snoozed', () {
    expect(lines, contains('TRIGGER;RELATED=END:-PT23H'));
    expect(lines, contains('TRIGGER;VALUE=DATE-TIME:20261218T063000Z'));
    expect(lines, contains('X-WEBWORK-AT:2026-12-18T07:30+01:00'));
    expect(lines, contains('ACKNOWLEDGED:20261218T063100Z'));
    expect(lines, contains('RELATED-TO;RELTYPE=SNOOZE:water-alarm-2'));
    expect(lines, contains('TRIGGER;VALUE=DATE-TIME:20261218T064100Z'));
  });

  test('WONEB5-4: a rule without an RRULE travels as X-WEBWORK-REPEAT', () {
    expect(
      lines,
      contains(r'X-WEBWORK-REPEAT:rule=after\;every=2\;unit=weeks'),
    );
    final rotate = lines.indexOf('UID:rotate');
    final end = lines.indexOf('END:VTODO', rotate);
    expect(
      lines.sublist(rotate, end).where((l) => l.startsWith('RRULE')),
      isEmpty,
    );
  });

  test('WONEB5-5: another program\'s reading — the standard properties alone '
      'give the rule, the schedule, the flag and the reminders', () {
    final back = _codec.decode(_withoutFields(exported));
    final byId = {for (final t in back.todos) t.todo.id: t.todo};
    final water = byId['water']!;
    expect(water.repeat!.toMap(), _watering().repeat!.toMap());
    expect(water.repeatCount, 3);
    expect(water.remind!.toMap(), {'rule': 'daily', 'time': '07:30'});
    expect(water.flag, isTrue);
    expect(water.start, DateTime.utc(2026, 12, 1));
    expect(water.due, DateTime.utc(2027, 1, 1));
    expect(water.status, TomTodoStatus.notStarted);
    expect(
      [for (final r in water.reminders) r.toMap()],
      [
        {'before': 'P1D', 'time': '09:00'},
        {
          'at': '2026-12-18T07:30+01:00',
          'snoozed_until': '2026-12-18T06:41Z',
          'acknowledged': '2026-12-18T06:31Z',
        },
      ],
    );
    expect(byId['rotate']!.repeat!.toMap(), _rotate().repeat!.toMap());
  });

  test('WONEB5-6: a foreign timed DUE on a task that does not repeat rings '
      'at that moment', () {
    final back = _codec.decode(
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
      'BEGIN:VTODO\r\nUID:x\r\nSUMMARY:Call\r\nDUE:20261220T170000\r\n'
      'END:VTODO\r\nEND:VCALENDAR\r\n',
    );
    final todo = back.todos.single.todo;
    expect(todo.due, DateTime.utc(2026, 12, 20));
    expect(todo.reminders.single.at, '2026-12-20T17:00Z');
    expect(back.warnings, isEmpty);
  });

  test('WONEB5-7: a foreign RRULE the item rule cannot state is reported and '
      'the item keeps no repetition', () {
    final back = _codec.decode(
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
      'BEGIN:VTODO\r\nUID:y\r\nSUMMARY:Y\r\nDUE;VALUE=DATE:20261220\r\n'
      'DTSTART;VALUE=DATE:20261220\r\nRRULE:FREQ=HOURLY\r\n'
      'END:VTODO\r\nEND:VCALENDAR\r\n',
    );
    expect(back.todos.single.todo.repeat, isNull);
    expect(
      back.warnings.map((w) => w.kind),
      contains(ICalendarWarningKind.unsupportedRecurrence),
    );
  });
}
