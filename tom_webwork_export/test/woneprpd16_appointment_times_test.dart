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
import 'package:tom_webwork_export/tom_webwork_export.dart';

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
  setUp(installExportTexts);
  group('WONEPRPD16 — an export is the same on every machine', () {
    WebworkDocument document() => WebworkDocument(rootId: 'c')
      ..attachSection(
        WebworkSection(
          id: 'c',
          headline: 'Team calendar',
          type: WebworkBodyKind.calendar,
          content: const WebworkCalendarCodec().contentFromAppointments([
            meeting(),
          ]),
        ),
      );

    test(
      'WONEPRPD16-14: print and copy state UTC and where it was created',
      () {
        final text = webworkRenderClipboard(
          document: document(),
          rootId: 'c',
        ).text;
        expect(text, contains('2026-07-22 09:00–10:00 UTC'));
        expect(text, contains('11:00–12:00 where created (UTC+02:00)'));
        expect(
          text,
          isNot(contains('local')),
          reason: 'an export has no device to be local to',
        );

        final html = webworkRenderPrint(
          document: document(),
          rootId: 'c',
          request: const WebworkPrintRequest(),
          printedAt: DateTime.utc(2026, 9, 29),
        ).html;
        expect(html, contains('09:00–10:00 UTC'));
        expect(html, isNot(contains('local (UTC')));
      },
    );
  });
}
