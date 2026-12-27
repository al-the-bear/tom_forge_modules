/// The Calendar area (D4 §2.1, D9 §5's workspace view): every calendar of
/// the open documents on one view.
///
/// - **Left panel.** The calendars — each calendar section, each document's
///   sidecar appointments (the folder's, D11 §6.1) and the items with a date
///   — each shown or hidden; a month picker choosing the day; a search
///   field.
/// - **Middle panel.** Month, week and day views and the agenda, the view
///   the registry holds (`WebworkContentViewRegistry.calendarArea`; the
///   composition package registers `tom_calendar_ui`'s), over the entries
///   of a day: the appointments of the event indexes (repeated ones
///   expanded) and every item with a due date or a reminder (D2 §6a: what
///   the smart lists gather, on the day it is scheduled), drawn as an
///   appointment of its own.
/// - **Opening** an appointment opens its calendar section in Documents (a
///   sidecar appointment its anchored section); an item opens in the
///   reminder editor, which writes to its home store.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../content/attachment.dart' show webworkUiScope;
import '../../content/content_view_registry.dart';
import '../../items/links_panel.dart';
import '../../shell/app_state.dart';
import '../../shell/areas.dart' show WebworkAreaIds;
import '../../texts/package_scope.dart';
import '../gathering.dart';
import '../reminders/smart_list_pane.dart';
import '../section_areas.dart' show webworkAreaShown;
import '../todos/todos_area.dart'
    show webworkTodoItemWritable, webworkWriteTodoItem;

/// The ids of the Calendar area and its left tabs.
abstract final class WebworkCalendarIds {
  static const area = 'calendar';
  static const calendarsTab = 'calendar-calendars';
  static const linksTab = 'calendar-links';

  /// The calendar of the items with a date.
  static const itemsCalendar = 'items';
}

/// The Calendar area's day, the calendars hidden and the search words.
class WebworkCalendarAreaState extends ChangeNotifier {
  DateTime? _day;
  final Set<String> _hidden = {};
  String _query = '';

  /// The day shown; null: today.
  DateTime? get day => _day;
  Set<String> get hidden => Set.unmodifiable(_hidden);
  String get query => _query;

  void showDay(DateTime day) {
    _day = DateTime(day.year, day.month, day.day);
    notifyListeners();
  }

  void toggle(String calendar) {
    if (!_hidden.remove(calendar)) _hidden.add(calendar);
    notifyListeners();
  }

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }
}

/// One calendar of the left panel.
class WebworkCalendarSource {
  const WebworkCalendarSource({
    required this.key,
    required this.label,
    this.locator,
    this.sectionId,
    this.shared = false,
  });

  /// `section:<locator>#<id>`, `shared:<locator>` or [WebworkCalendarIds.itemsCalendar].
  final String key;
  final String label;
  final String? locator;
  final String? sectionId;
  final bool shared;
}

/// The calendars: each calendar section of the open documents, each
/// document's sidecar appointments, then the items with a date.
List<WebworkCalendarSource> webworkCalendarSources(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return [
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries) ...[
      for (final section in document.sections.values)
        if (section.type == WebworkBodyKind.calendar)
          WebworkCalendarSource(
            key: 'section:$locator#${section.id}',
            label: section.headline,
            locator: locator,
            sectionId: section.id,
          ),
      if ((app.eventIndexFor(locator)?.entries ?? const []).any(
        (e) => e.origin == WebworkIndexSource.collaboration,
      ))
        WebworkCalendarSource(
          key: 'shared:$locator',
          label: textScope.text(
            'calendarArea.sharedCalendarText.label',
            params: {
              'document':
                  document.sections[document.rootId]?.headline ?? locator,
            },
          ),
          locator: locator,
          shared: true,
        ),
    ],
    WebworkCalendarSource(
      key: WebworkCalendarIds.itemsCalendar,
      label: textScope.text('calendarArea.itemsCalendarText.label'),
    ),
  ];
}

/// The appointment an item with a date is drawn as: at its scheduled moment
/// (half an hour) when it has a reminder, all day on its due date else.
CalendarAppointment webworkItemAppointment(
  TomItem item, {
  required String dueTime,
}) {
  final timed = item.reminders.isNotEmpty;
  final at = tomScheduledMoment(item, dueTime: dueTime)!;
  if (!timed) {
    final day = item.due!;
    final date = DateTime.utc(day.year, day.month, day.day);
    return CalendarAppointment(
      id: item.id,
      title: item.headline,
      start: date,
      end: date,
      allDay: true,
    );
  }
  final start = at.toUtc();
  return CalendarAppointment(
    id: item.id,
    title: item.headline,
    start: start,
    end: start.add(const Duration(minutes: 30)),
  );
}

/// The entries of [day] (a date in the clock's frame): the shown calendars'
/// appointments and the items with a date scheduled that day, matching
/// the search words.
List<WebworkCalendarEntry> webworkCalendarEntriesOn(
  WebworkAppState app,
  DateTime day,
) {
  final state = app.calendarArea;
  final query = state.query.trim().toLowerCase();
  bool matches(String title) =>
      query.isEmpty || title.toLowerCase().contains(query);
  final frame = app.clock.frame;
  final entries = <WebworkCalendarEntry>[];
  for (final locator in app.workspace.documents.keys) {
    final index = app.eventIndexFor(locator);
    if (index == null) continue;
    for (final event in index.eventsOnDayIn(day, frame)) {
      final shared = event.origin == WebworkIndexSource.collaboration;
      final calendar = shared
          ? 'shared:$locator'
          : 'section:$locator#${event.ownerId}';
      if (state.hidden.contains(calendar) || !matches(event.payload.title)) {
        continue;
      }
      entries.add(
        WebworkCalendarEntry(
          key: '$calendar/${event.payload.id}/${event.payload.start}',
          appointment: event.payload,
          series: index.seriesOf(event.payload.id),
          shared: shared,
          locator: locator,
          sectionId: event.ownerId,
        ),
      );
    }
  }
  if (!state.hidden.contains(WebworkCalendarIds.itemsCalendar)) {
    final dueTime = webworkDueTime(app);
    for (final item in webworkSmartListItemsOf(
      app,
      WebworkCalendarIds.area,
      const WebworkSmartListRef.builtIn(TomBuiltInSmartList.scheduled),
      const TomSmartListFilters(),
      now: app.clock.now(),
    )) {
      final payload = item.entry.payload;
      final at = tomScheduledMoment(payload, dueTime: dueTime)?.toLocal();
      if (at == null ||
          at.year != day.year ||
          at.month != day.month ||
          at.day != day.day ||
          !matches(payload.headline)) {
        continue;
      }
      entries.add(
        WebworkCalendarEntry(
          key: 'item:${_itemKey(item)}',
          appointment: webworkItemAppointment(payload, dueTime: dueTime),
          item: true,
        ),
      );
    }
  }
  return entries;
}

String _itemKey(WebworkGatheredItem item) => item.todoFile != null
    ? 'file:${item.todoFile}#${item.entry.id}'
    : 'doc:${item.locator}#${item.entry.id}';

/// Opens [entry] in its own view: an appointment's calendar section (a
/// sidecar appointment's anchored section) in Documents; an item in the
/// reminder editor, whose answer is written to its home store.
Future<void> webworkOpenCalendarEntry(
  BuildContext context,
  WebworkAppState app,
  WebworkCalendarEntry entry,
) async {
  if (entry.item) {
    final key = entry.key.substring('item:'.length);
    WebworkGatheredItem? item;
    for (final candidate in webworkGather(app, WebworkCalendarIds.area).items) {
      if (_itemKey(candidate) == key) item = candidate;
    }
    if (item == null) return;
    final found = item;
    final edited = await webworkInPackageScope(
      'tom_todo_ui',
      () => showTomReminderEditor(
        context,
        item: found.entry.payload,
        now: app.clock.now(),
        readOnly: !webworkTodoItemWritable(app, found),
        dueTime: webworkDueTime(app),
      ),
    );
    if (edited == null) return;
    await webworkWriteTodoItem(
      app,
      found,
      (draft) => webworkApplyReminderEdit(draft, edited),
      label: const ForgeText.id('reminders.editText.label'),
    );
    return;
  }
  final locator = entry.locator;
  final sectionId = entry.sectionId;
  if (locator == null || sectionId == null) return;
  if (!app.workspace.documents.containsKey(locator)) return;
  app.areaLayout.selectArea(WebworkAreaIds.documents);
  app.tabs.openSection(locator: locator, sectionId: sectionId);
}

/// The Calendar area: its left tabs and its middle panel.
TomAreaRegistration webworkCalendarArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkCalendarIds.area,
    title: () => textScope.text('areas.calendarView.title'),
    icon: Icons.calendar_month_outlined,
    grade: () => textScope.auth('areas.calendarView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkCalendarIds.calendarsTab,
        title: () => textScope.text('areas.calendar.calendarsTab.text'),
        icon: Icons.event_note_outlined,
        grade: () => textScope.auth('areas.calendar.calendarsTab'),
        builder: (_) => WebworkCalendarsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkCalendarIds.linksTab,
        title: () => textScope.text('areas.calendar.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.calendar.linksTab'),
        builder: (_) => WebworkLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(
      builder: (_) => WebworkCalendarAreaPanel(app: app),
    ),
  );
}

/// The Calendars tab: search, the calendars shown or hidden, the month
/// picker.
class WebworkCalendarsPanel extends StatefulWidget {
  const WebworkCalendarsPanel({super.key, required this.app});

  final WebworkAppState app;

  static ValueKey<String> calendarKey(String key) =>
      ValueKey('webwork-calendar-source-$key');
  static const searchKey = Key('webwork-calendar-search');
  static const monthPickerKey = Key('webwork-calendar-month-picker');

  @override
  State<WebworkCalendarsPanel> createState() => _WebworkCalendarsPanelState();
}

class _WebworkCalendarsPanelState extends State<WebworkCalendarsPanel> {
  late final TextEditingController _search = TextEditingController(
    text: widget.app.calendarArea.query,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.calendarArea, app.workspace]),
      builder: (context, _) {
        final textScope = ForgeTextScope(webworkUiScope());
        final theme = Theme.of(context);
        final state = app.calendarArea;
        final today = app.clock.today();
        final day = state.day ?? DateTime(today.year, today.month, today.day);
        return ListView(
          children: [
            if (textScope.auth('calendarArea.searchField').isVisible)
              Padding(
                padding: const EdgeInsets.all(8),
                child: TextField(
                  enabled: textScope
                      .auth('calendarArea.searchField')
                      .isInteractive,
                  key: WebworkCalendarsPanel.searchKey,
                  controller: _search,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: textScope.text('calendarArea.searchField.label'),
                  ),
                  onChanged: (text) => state.query = text,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
              child: Text(
                textScope.text('calendarArea.calendarsHeadingText.label'),
                style: theme.textTheme.labelLarge,
              ),
            ),
            for (final source in webworkCalendarSources(app))
              CheckboxListTile(
                key: WebworkCalendarsPanel.calendarKey(source.key),
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: !state.hidden.contains(source.key),
                onChanged: (_) => state.toggle(source.key),
                title: Text(source.label),
                secondary: Icon(
                  source.shared
                      ? Icons.people_outline
                      : source.key == WebworkCalendarIds.itemsCalendar
                      ? Icons.checklist
                      : Icons.event,
                  size: 18,
                ),
              ),
            CalendarDatePicker(
              key: WebworkCalendarsPanel.monthPickerKey,
              initialDate: day,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              onDateChanged: state.showDay,
            ),
          ],
        );
      },
    );
  }
}

/// The middle panel: the registered calendar view over the area's entries.
class WebworkCalendarAreaPanel extends StatelessWidget {
  const WebworkCalendarAreaPanel({super.key, required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.calendarArea,
      app.workspace,
      app.gathering,
      app.areaLayout,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      if (!webworkAreaShown(app, WebworkCalendarIds.area)) {
        return const SizedBox.shrink();
      }
      final builder = app.registry.calendarArea;
      if (builder == null) {
        return Center(
          child: Text(textScope.text('calendarArea.noViewText.label')),
        );
      }
      final today = app.clock.today();
      return builder(
        context,
        WebworkCalendarAreaData(
          entriesOn: (day) => webworkCalendarEntriesOn(app, day),
          day:
              app.calendarArea.day ??
              DateTime(today.year, today.month, today.day),
          clock: app.clock,
          onOpen: (entry) =>
              unawaited(webworkOpenCalendarEntry(context, app, entry)),
        ),
      );
    },
  );
}
