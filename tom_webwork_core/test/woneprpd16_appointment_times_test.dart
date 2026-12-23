/// woneprpd16 — how an appointment's time is said.
///
/// Every surface gives a time in UTC, beside the wall clock of the place the
/// appointment was created in; a screen adds the device's. An export is given
/// no device, so what it writes is the same on every machine — which is the
/// property the serialize visitor exists to keep.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'support/texts.dart';

const tokyo = CalendarTimeFrame.fixed(Duration(hours: 9));
const berlin = CalendarTimeFrame.fixed(Duration(hours: 2));

CalendarAppointment meeting({String? createdIn = '+02:00'}) =>
    CalendarAppointment(
      id: 'a',
      title: 'Review',
      start: DateTime.utc(2026, 7, 22, 9),
      end: DateTime.utc(2026, 7, 22, 10),
      createdIn: createdIn,
    );

void main() {
  // The calendar model's words, as a root mounts them.
  setUp(installCoreTexts);
  group('WONEPRPD16 — the created-in offset', () {
    test('WONEPRPD16-1: it is stored, in its place in the field order, and '
        'read back', () {
      final map = meeting().toMap();
      expect(map.keys.toList(), ['id', 'title', 'start', 'end', 'createdIn']);
      expect(map['createdIn'], '+02:00');
      expect(CalendarAppointment.fromMap(map), meeting());
      expect(CalendarAppointment.fromMap(map).createdIn, '+02:00');
    });

    test('WONEPRPD16-2: an appointment without one says nothing about it', () {
      expect(
        meeting(createdIn: null).toMap().containsKey('createdIn'),
        isFalse,
      );
    });

    test('WONEPRPD16-3: only an offset a place keeps is accepted', () {
      for (final good in ['+00:00', '-12:00', '+14:00', '+05:30', '-03:30']) {
        expect(
          CalendarAppointment.encodeOffset(
            CalendarAppointment.parseOffset(good),
          ),
          good,
        );
      }
      for (final bad in [
        '02:00',
        '+2:00',
        '+15:00',
        '-13:00',
        'Europe/Berlin',
        '+02:60',
        '',
      ]) {
        expect(
          () => meeting(createdIn: bad),
          throwsFormatException,
          reason: bad,
        );
      }
    });

    test('WONEPRPD16-4: it travels with the appointment through every '
        'editing transform', () {
      final series = CalendarAppointment(
        id: 'a',
        title: 'Review',
        start: DateTime.utc(2026, 7, 22, 9),
        end: DateTime.utc(2026, 7, 22, 10),
        createdIn: '+02:00',
        recurrence: 'FREQ=DAILY;COUNT=3',
      );
      expect(series.copy().createdIn, '+02:00');
      expect(
        series.occurrenceAt(DateTime.utc(2026, 7, 23, 9)).createdIn,
        '+02:00',
      );
      expect(
        CalendarAppointmentEditing.setAllDay(series, true).createdIn,
        '+02:00',
      );
      expect(
        CalendarOccurrenceEdit.deleteOccurrence(
          [series],
          appointmentId: 'a',
          occurrenceStart: DateTime.utc(2026, 7, 23, 9),
        ).single.createdIn,
        '+02:00',
      );
      final detached = CalendarOccurrenceEdit.detachOccurrence(
        [series],
        appointmentId: 'a',
        occurrenceStart: DateTime.utc(2026, 7, 23, 9),
        edited: series.occurrenceAt(DateTime.utc(2026, 7, 23, 9)),
        newId: 'b',
      );
      expect(detached.map((a) => a.createdIn), everyElement('+02:00'));
    });

    test('WONEPRPD16-5: it round-trips through iCalendar, and the instants '
        'stay UTC', () {
      const codec = WebworkICalendarCodec();
      final ics = codec.encode(
        events: [ICalendarEvent(appointment: meeting())],
      );
      expect(ics, contains('X-WEBWORK-CREATED-IN:+02:00'));
      expect(ics, contains('DTSTART:20260722T090000Z'));
      final decoded = codec.decode(ics);
      expect(decoded.events.single.appointment, meeting());
      expect(decoded.warnings, isEmpty);
    });

    test('WONEPRPD16-6: an offset that is not one is reported and dropped, '
        'and the event is still imported', () {
      const codec = WebworkICalendarCodec();
      final ics = codec
          .encode(events: [ICalendarEvent(appointment: meeting())])
          .replaceFirst(
            'X-WEBWORK-CREATED-IN:+02:00',
            'X-WEBWORK-CREATED-IN:Europe/Berlin',
          );
      final decoded = codec.decode(ics);
      expect(decoded.events.single.appointment.createdIn, isNull);
      expect(
        decoded.events.single.appointment.start,
        DateTime.utc(2026, 7, 22, 9),
      );
      expect(decoded.warnings.single.message, contains('not an offset'));
    });
  });
}
