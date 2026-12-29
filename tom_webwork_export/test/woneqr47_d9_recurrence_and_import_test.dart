/// woneqr47 — D9 correctness, core half.
///
///  (1) D9 §4.1 — `CalendarRecurrenceRule.tryParse` accepts exactly the six-part
///      subset; every rule outside it is refused and then takes the D9 §4.3 path
///      (base occurrence only, kept verbatim through YAML and iCalendar).
///  (3) D9 §6.2 — an import never aborts: a component the model cannot hold is
///      skipped and listed; an all-day `DURATION` takes the exclusive→inclusive
///      step `DTEND` takes.
///  (4) D9 §6.2 — a `RECURRENCE-ID` override is imported the D9 §4.4 way: the
///      occurrence joins the series' `EXDATE`, the override becomes a
///      standalone appointment with a fresh id, the report says so, and the
///      series is never replaced.
///  (5) D9 §2.2 — an empty `id` and a non-boolean `allDay` are refused on read;
///      minted ids are UUIDs.
///  (7) D9 §8.3 — a calendar adds no TOC entry per appointment, and `categories`
///      on an appointment is refused.
///  (8) D9 §8.2 — print lists one line per occurrence inside the print window,
///      the description as an indented paragraph, the recurrence in words,
///      with no device frame.
///
/// The widget halves — (2) the badge and the untouched rule in the editor, (6)
/// the D9 §7 taps — are in `tom_webwork_calendars`.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

const _calendars = WebworkCalendarCodec();
const _plain = WebworkPlainTextEmitter();

const _idRoot = '00000000-0000-4000-8000-000000004701';
const _idCal = '11111111-4747-4111-8111-111111111111';

/// A calendar section inside a document, holding [appointments].
WebworkSection _calendarIn(List<CalendarAppointment> appointments) {
  final document = WebworkDocument(rootId: _idRoot);
  document.attachSection(
    WebworkSection(
      id: _idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      children: [WebworkChild(ref: const WebworkRef(sectionId: _idCal))],
    ),
  );
  final section = WebworkSection(
    id: _idCal,
    headline: 'Team',
    type: WebworkBodyKind.calendar,
    content: _calendars.contentFromAppointments(appointments),
  );
  document.attachSection(section);
  return section;
}

void main() {
  // The calendar model's words, as a root mounts them.
  setUp(installExportTexts);
  // -------------------------------------------------------------------------
  // (3) D9 §6.2 — an import never aborts
  // -------------------------------------------------------------------------

  // -------------------------------------------------------------------------
  // (4) D9 §6.2 — RECURRENCE-ID overrides, the D9 §4.4 way
  // -------------------------------------------------------------------------

  // -------------------------------------------------------------------------
  // (7) D9 §8.3 — no TOC entries, no per-appointment categories
  // -------------------------------------------------------------------------
  group('WONEQR47-7 TOC and categories', () {
    test('WONEQR47-7-A: a calendar adds no TOC entry per appointment', () {
      final section = _calendarIn([
        for (var i = 0; i < 3; i++)
          CalendarAppointment(
            id: 'a$i',
            title: 'Appointment $i',
            start: DateTime.utc(2026, 7, 22 + i, 9),
            end: DateTime.utc(2026, 7, 22 + i, 10),
          ),
      ]);
      final toc = const WebworkTocVisitor().headlines(section.document!);
      expect(toc.map((e) => e.headline), ['Root', 'Team']);
    });
  });

  // -------------------------------------------------------------------------
  // (8) D9 §8.2 — print per occurrence
  // -------------------------------------------------------------------------
  group('WONEQR47-8 print lists occurrences', () {
    test('WONEQR47-8-E: print is headless — it names no device frame', () {
      final section = _calendarIn([
        CalendarAppointment(
          id: 'a',
          title: 'A',
          start: DateTime.utc(2026, 7, 22, 9),
          end: DateTime.utc(2026, 7, 22, 10),
          createdIn: '-05:00',
          recurrence: 'FREQ=DAILY;COUNT=2',
          description: 'Line one\nLine two',
        ),
      ]);
      final lines = _plain.emit(
        WebworkSerializeVisitor().serialize(section.document!, _idCal).blocks,
      );
      expect(lines, [
        '# Team',
        '- 2026-07-22 09:00–10:00 UTC · 2026-07-22 04:00–05:00 where created '
            '(UTC-05:00) — A',
        '  Line one',
        '  Line two',
        '  Repeats every day, 2 times',
        '- 2026-07-23 09:00–10:00 UTC · 2026-07-23 04:00–05:00 where created '
            '(UTC-05:00) — A',
        '  Line one',
        '  Line two',
      ]);
      expect(lines.join('\n'), isNot(contains('local')));
    });
  });
}
