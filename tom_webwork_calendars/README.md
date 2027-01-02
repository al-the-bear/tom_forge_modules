# tom_webwork_calendars

Webwork's **calendar content type** (D9, strategy §2.3 C5): the binding of a
`calendar` section to `tom_calendar_ui`'s calendar view. The view itself —
the month, two-week and week grids, the day list, the appointment overlay and
the occurrence actions — is `tom_calendar_ui`'s `TomCalendarView`, over
`tom_calendar_model` appointments; this package keeps only what ties it to a
Webwork document.

**Kept as its own package, not folded into W5.** What is left is the section
binding `WebworkCalendarSectionView`, and it stays here rather than in
`tom_webwork_documents` because it follows the D11 collaboration store and
the D2 §8.2 change stream of one section — a content type's concern, beside
the other type packages (`tom_webwork_spreadsheets`, `tom_webwork_todos`),
which the content-view registration (`tom_webwork_views`) names one by one.

- **The timezone boundary (D9 §3 rule 2)** — every surface reads "now" and the
  reader's frame from one `CalendarClock`: `WebworkCalendarSectionView.clock`, which
  the content-view registration sets to the app state's clock — the device's
  clock and zone (`CalendarClock.system`) unless a host or a test supplies
  another. `tom_calendar_ui`'s `TomDateField` and `TomTimeField` are where UTC storage
  becomes the reader's display and back, through the `frame` they are given:
  `frame.wall` for what is shown, `frame.instant` for what is emitted. They
  are the **only** place it happens — the model, the codec and the D9 §4.2
  expander stay UTC-only, which is what keeps a sync job and an agent
  deterministic. The exception is D9 §3 rule 3: an all-day value is
  timezone-free, so `TomDateField` is given `CalendarTimeFrame.utc` for it, because putting a
  date-only instant through an offset moves the day itself. The grid follows:
  `WebworkCalendarSectionView` opens on the clock's today, holds its focused and
  selected days as dates in the clock's frame and asks
  `WebworkEventIndex.eventsOnDayIn(date, frame)`, since a month cell asking
  the UTC question paints a 23:00 event one square to the left. A square is a
  **date**: the grid names it by year, month and day, and those fields are
  taken as they are rather than read as a moment, which west of UTC would be
  the evening before.

  Where the editor turns an instant into a day it passes the clock's frame
  to the core transform — the all-day toggle, a series replaced in the other
  form — so the day produced is the day its own date field was showing. The
  repeat control does the same for the days a rule names: a timed series is
  stored against its UTC start, so `BYDAY` is a UTC weekday, and the control
  shows and takes the reader's, converting by the day the two differ at the
  series start. "Until" is a day, and a timed series ends when that day ends
  in the frame.

  The day list and the editor say a time with
  `calendarDescribeTimes(…, local: clock.frame)`: in UTC, in the reader's
  frame, and where the appointment was created when that is a third place.
  An appointment made here records the frame's offset as its `createdIn`.

  **The suite asserts in the device's frame and says so.** A test that says
  "these events are on the 22nd" is speaking of the day a user reads, so its
  fixtures are wall-clock times on this machine — `at(2026, 7, 22, 9)` in
  `test/support/frame.dart` — and everything compared with them is derived
  from the same expression. The wire form is tested apart from any day, on
  literal strings. `testkit :test --profile zones` runs the suite once per
  zone from UTC-11 to UTC+14 (the `zones` profile of `buildkit.yaml`); a
  machine has one zone, and a day read in the wrong frame
  shows only in the others.
- **`occurrence.key`** — the extension `WebworkCalendarEventKey` on an
  index entry gives the widget key one *occurrence* carries, through
  `tom_calendar_ui`'s `tomCalendarEventKey`. Per-occurrence rather than
  per-appointment, because a weekly series paints several rows in a month and
  they cannot share a key.
- **`WebworkEventIndex` and its entries are in `tom_webwork_core`** —
  the aggregation of the two places an appointment can live (a calendar
  section's body — the Webwork strategy, section 5.3 — and the sidecar
  collaboration file of its section 6.1, keyed by section UUID) plus the
  D9 §4.2 live recurrence expansion. They moved there for the same
  reason the model did: the D9 §6.2 export is driven from `tom_webwork_ui`,
  which may not name a content-type package, so a shell that needed the
  aggregate could only have computed it a second time. In both cases "open the
  event" means "open that section".
- **`WebworkCalendarSectionView`** — the section binding. It is given the
  calendar `section` and the folder's D11 store, and **owns** its index:
  built once per section and store, then followed from the document's change
  stream (filtered to this section) and the store's, so an edit, an undo or a
  sidecar appointment reaches the day list with no rebuild and a parent
  rebuild keeps it. It hands `TomCalendarView` the day's occurrences —
  editable when the appointment is in this section's own body and the view is
  not `readOnly`, shared when it comes from the sidecar (the Webwork
  strategy, section 6.1) — and stores each labelled edit in the section's
  body through the codec, as one D2 §2.3 write with its own inverse. What the view does not edit opens its section
  over the calendar (the overlay pattern), rendered by Webwork's own
  scope-aware renderer. A tapped row is reported as the D2 §4.1 block anchor
  when the event is this section's and resolves in its body. The add button
  is the D12 §3.3 table's `webwork.calendar.addAppointment`, which the
  binding hands to the table through `onActionFocus` and performs through the
  view's `TomCalendarController`, on the selected day. The view is
  constructed in the `tom_calendar_ui` scope, which the composition roots
  mount; its texts and grades are that package's.
  What the view does on a tap — create on an empty day at 09:00, edit a
  standalone appointment, the D9 §4.4 four-action menu on a series, the
  custom-recurrence badge, filling a bounded height and scrolling otherwise
  — is described in `tom_calendar_ui`'s README.
- **iCalendar (RFC 5545)** export/import is `tom_calendar_model`'s
  `ICalendarCodec`, with Webwork's dialect (`WebworkICalendarCodec`) in
  `tom_webwork_core`, because the codec is needed with no Flutter in scope; `WebworkEventIndex.toICalEvents` (also core) bridges to it with the
  `X-WEBWORK-SECTION` anchors preserved.

## Entry point

`package:tom_webwork_calendars/tom_webwork_calendars.dart` — the only one. It
pulls in `tom_calendar_ui` and Flutter; the appointment model, the codec and the
iCalendar codec are all in `tom_webwork_core` and need neither.

## Example

```dart
import 'package:tom_webwork_calendars/tom_webwork_calendars.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

void main() {
  final section = WebworkSection(
    id: '11111111-1111-4111-8111-111111111111',
    headline: 'Team calendar',
    type: WebworkBodyKind.calendar,
    content: {
      'appointments': [
        {
          'id': 'r1',
          'title': 'Weekly sync',
          'start': '2026-07-22T09:00:00Z',
          'end': '2026-07-22T10:00:00Z',
          'recurrence': 'FREQ=WEEKLY;COUNT=4',
          'exceptions': ['2026-07-29T09:00:00Z'],
        },
      ],
    },
  );

  // The index itself is `tom_webwork_core`'s — the D9 §6.2 export reads it
  // from the shell, which may not name this package.
  final index = WebworkEventIndex.build(sections: [section]);
  print(index.entries.length); // 1 — one stored appointment…

  // …expanded live into the occurrences of the day asked for.
  print(index.eventsOn(DateTime.utc(2026, 7, 22)).length); // 1
  print(index.eventsOn(DateTime.utc(2026, 7, 29)).length); // 0 — an exception
  final occurrence = index.eventsOn(DateTime.utc(2026, 8, 5)).single;
  print(occurrence.payload.start); // 2026-08-05 09:00:00.000Z

  // What this package adds: the widget key that occurrence carries, which is
  // per-occurrence rather than per-appointment — a weekly series paints four
  // rows and they cannot share one key.
  print(occurrence.key.value); // event-r1@2026-08-05T09:00:00.000Z
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

License: BSD-3-Clause (see `LICENSE`).

Status: 0.2.0 — green under `flutter test`, with no network, credential or
device needed.
