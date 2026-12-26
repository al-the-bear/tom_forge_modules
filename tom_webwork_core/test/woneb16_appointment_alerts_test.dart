/// 06_woneb16 — how long before an appointment its notification comes.
///
/// - S1: the `notifications` group's `appointmentAlerts` defaults to one
///   alert 10 minutes before, is written only when it differs, and reads an
///   empty list as *none*;
/// - S2: it takes at most five leads `<n>m`, `<n>h`, `<n>d`, kept soonest
///   first and each moment once; anything else is refused;
/// - S3: a calendar section with an appointment's own alerts round-trips
///   through the calendar codec and conforms to the published section schema.
library;

import 'package:test/test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'support/published_schemas.dart';

void main() {
  test('S1: the default is one alert 10 minutes before; only a change is '
      'written [1226]', () {
    const defaults = WebworkNotificationSettings.defaults;
    expect(defaults.appointmentAlerts, ['10m']);
    expect(defaults.appointmentAlertLeads, [
      CalendarAlertLead(10, CalendarAlertUnit.minutes),
    ]);
    expect(defaults.toMap().containsKey('appointmentAlerts'), isFalse);

    final none = WebworkNotificationSettings.fromMap({
      'appointmentAlerts': <String>[],
    });
    expect(none.appointmentAlertLeads, isEmpty);
    expect(none.toMap()['appointmentAlerts'], isEmpty);
    expect(WebworkNotificationSettings.decode(none.encode()), none);
  });

  test(
    'S2: at most five leads, kept soonest first, each moment once [1226]',
    () {
      final settings = WebworkNotificationSettings.fromMap({
        'appointmentAlerts': ['1d', '10m', '2h', '120m'],
      });
      expect(settings.appointmentAlerts, ['10m', '2h', '1d']);
      expect(WebworkNotificationSettings.decode(settings.encode()), settings);
      for (final wrong in [
        '10m',
        ['10s'],
        ['1m', '2m', '3m', '4m', '5m', '6m'],
        [10],
      ]) {
        expect(
          () =>
              WebworkNotificationSettings.fromMap({'appointmentAlerts': wrong}),
          throwsA(isA<WebworkFormatException>()),
          reason: '$wrong',
        );
      }
    },
  );

  test('S3: an appointment\'s own alerts travel with the calendar section and '
      'conform to the published schema [1226]', () {
    const codec = WebworkCalendarCodec();
    final section = WebworkSection(
      id: '7f3c9e21-1111-4a5b-8c6d-0000000000c1',
      headline: 'Meetings',
      type: WebworkBodyKind.calendar,
      content: {
        'appointments': [
          CalendarAppointment(
            id: 'standup',
            title: 'Stand-up',
            start: DateTime.utc(2026, 12, 28, 9),
            end: DateTime.utc(2026, 12, 28, 9, 15),
            alerts: [
              CalendarAlertLead(5, CalendarAlertUnit.minutes),
              CalendarAlertLead(1, CalendarAlertUnit.days),
            ],
          ).toMap(),
          CalendarAppointment(
            id: 'quiet',
            title: 'Focus',
            start: DateTime.utc(2026, 12, 28, 10),
            end: DateTime.utc(2026, 12, 28, 12),
            alerts: const [],
          ).toMap(),
        ],
      },
    );
    final appointments = codec.appointmentsFromSection(section);
    expect(appointments.first.alerts, [
      CalendarAlertLead(5, CalendarAlertUnit.minutes),
      CalendarAlertLead(1, CalendarAlertUnit.days),
    ]);
    expect(appointments.last.alerts, isEmpty);
    expectSectionConforms(section);
  });
}
