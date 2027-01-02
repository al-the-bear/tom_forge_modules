/// Webwork's **calendar content type** (Webwork strategy, section 2.3 C5): the
/// calendar section's editor.
///
/// - [WebworkCalendarSectionView] — `tom_calendar_ui`'s `TomCalendarView`
///   bound to a calendar section: the occurrences come from the section's
///   followed event index (its strategy section 5.3 body plus the folder's
///   strategy section 6.1 sidecar), the section's own are written through the
///   D2 §2.3 mutation API, a sidecar event opens the section it is anchored on
///   in an overlay, and the view reports the D2 §4.1 block anchor and the
///   D12 §3.3 action focus.
///
/// The calendar view itself — month, two-week and week grid, the day list,
/// the D9 §4.4 occurrence actions, the D9 §4.3 custom-recurrence badge — and
/// the appointment editor and fields are `tom_calendar_ui`'s; the appointment
/// model, recurrence, occurrence edits and iCalendar are `tom_calendar_model`'s;
/// the event index (`WebworkEventIndex`), the section codec and Webwork's
/// iCalendar dialect are `tom_webwork_core`'s.
///
/// License: BSD-3-Clause.
library;

export 'src/calendar_section_view.dart';
