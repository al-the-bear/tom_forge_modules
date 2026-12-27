/// 07_woneb9 — the Calendar, Boards, Passwords and Scripting areas (D4
/// §2.1).
///
/// - C1: a day's calendar entries: the appointments of the calendar
///   sections and the items with a date (D2 §6a), each calendar hidden by
///   its checkbox, narrowed by the search;
/// - C2: the middle panel draws the registered calendar view; an
///   appointment opens its section in Documents; without a registered view
///   it says so;
/// - S1: Boards lists every kanban section by document and draws the chosen
///   one with its frame; the search narrows;
/// - S2: Passwords lists only the KDBX documents' password sections;
/// - S3: Scripting lists the script sections, the run history, and carries
///   the Scripts and Output tabs;
/// - F1: the areas are registered, the interim Boards tab is gone;
/// - F2: graded none, a section area's search is not offered.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _plan = 'mem:/w/plan.webwork';
const _vault = 'mem:/w/vault.webwork.kdbx';
const _root = '10000000-0000-4000-9000-0000000b9900';
const _cal = '20000000-0000-4000-9000-0000000b9900';
const _board = '30000000-0000-4000-9000-0000000b9900';
const _list = '40000000-0000-4000-9000-0000000b9900';
const _script = '50000000-0000-4000-9000-0000000b9900';
const _board2 = '60000000-0000-4000-9000-0000000b9900';
const _vaultRoot = '70000000-0000-4000-9000-0000000b9900';
const _login = '80000000-0000-4000-9000-0000000b9900';

final _now = DateTime(2026, 12, 27, 10);

WebworkDocument _planDocument() => WebworkDocument.of(
  rootId: _root,
  sections: [
    WebworkSection(
      id: _root,
      headline: 'Plan',
      type: WebworkBodyKind.container,
      children: [
        WebworkChild.slot(_cal),
        WebworkChild.slot(_board),
        WebworkChild.slot(_board2),
        WebworkChild.slot(_list),
        WebworkChild.slot(_script),
      ],
    ),
    WebworkSection(
      id: _cal,
      headline: 'Family',
      type: WebworkBodyKind.calendar,
      content: {
        'appointments': [
          {
            'id': 'dentist',
            'title': 'Dentist',
            'start': '2026-12-27T14:00:00Z',
            'end': '2026-12-27T15:00:00Z',
          },
        ],
      },
    ),
    WebworkSection(
      id: _board,
      headline: 'Sprint',
      type: WebworkBodyKind.kanban,
    ),
    WebworkSection(
      id: _board2,
      headline: 'Garden',
      type: WebworkBodyKind.kanban,
    ),
    WebworkSection(
      id: _list,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        TomItem(
          id: 'stamps',
          headline: 'Buy stamps',
          itemTypes: const ['reminder'],
          due: DateTime.utc(2026, 12, 27),
        ),
        TomItem(
          id: 'call',
          headline: 'Call Ada',
          itemTypes: const ['reminder'],
          reminders: [
            TomItemReminder(at: tomFormatMoment(DateTime(2026, 12, 28, 9))),
          ],
        ),
      ]),
    ),
    WebworkSection(id: _script, headline: 'Tidy', type: WebworkBodyKind.script),
  ],
);

WebworkDocument _vaultDocument() => WebworkDocument.of(
  rootId: _vaultRoot,
  sections: [
    WebworkSection(
      id: _vaultRoot,
      headline: 'Vault',
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot(_login)],
    ),
    WebworkSection(
      id: _login,
      headline: 'Bank login',
      type: WebworkBodyKind.password,
    ),
  ],
);

WebworkAppState _app() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
    clock: CalendarClock(now: () => _now, frame: CalendarTimeFrame.device),
  );
  addTearDown(app.dispose);
  app.workspace
    ..openDocument(
      WebworkOpenDocument(locator: _plan, document: _planDocument()),
    )
    ..openDocument(
      WebworkOpenDocument(locator: _vault, document: _vaultDocument()),
    );
  return app;
}

Future<void> _pump(
  WidgetTester tester,
  WebworkAppState app,
  Widget child,
) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(body: child),
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

List<String> _titles(WebworkAppState app, DateTime day) => [
  for (final e in webworkCalendarEntriesOn(app, day)) e.appointment.title,
];

void main() {
  testWidgets('C1: a day\'s entries — appointments and dated items — each '
      'calendar hidden by its checkbox, narrowed by the search [1227]', (
    tester,
  ) async {
    final app = _app();
    await _pump(tester, app, WebworkCalendarsPanel(app: app));
    expect(_titles(app, DateTime(2026, 12, 27)), ['Dentist', 'Buy stamps']);
    expect(_titles(app, DateTime(2026, 12, 28)), ['Call Ada']);
    final stamps = webworkCalendarEntriesOn(app, DateTime(2026, 12, 27)).last;
    expect(stamps.item, isTrue);
    expect(stamps.appointment.allDay, isTrue);
    final call = webworkCalendarEntriesOn(app, DateTime(2026, 12, 28)).single;
    expect(call.appointment.allDay, isFalse);
    expect(call.appointment.start, DateTime(2026, 12, 28, 9).toUtc());

    expect(
      find.byKey(WebworkCalendarsPanel.calendarKey('section:$_plan#$_cal')),
      findsOneWidget,
    );
    expect(find.byKey(WebworkCalendarsPanel.monthPickerKey), findsOneWidget);
    await tester.tap(
      find.byKey(
        WebworkCalendarsPanel.calendarKey(WebworkCalendarIds.itemsCalendar),
      ),
    );
    await tester.pump();
    expect(_titles(app, DateTime(2026, 12, 27)), ['Dentist']);
    app.calendarArea.toggle(WebworkCalendarIds.itemsCalendar);
    await tester.enterText(
      find.byKey(WebworkCalendarsPanel.searchKey),
      'stamp',
    );
    await tester.pump();
    expect(_titles(app, DateTime(2026, 12, 27)), ['Buy stamps']);
  });

  testWidgets('C2: the middle panel draws the registered view; an '
      'appointment opens its section in Documents; without a view it says '
      'so [1227]', (tester) async {
    final app = _app();
    app.areaLayout.selectArea(WebworkCalendarIds.area);
    await _pump(tester, app, WebworkCalendarAreaPanel(app: app));
    expect(
      find.text('No calendar view is registered in this build.'),
      findsOneWidget,
    );
    WebworkCalendarAreaData? seen;
    app.registry.calendarArea = (context, data) {
      seen = data;
      return Column(
        children: [
          for (final entry in data.entriesOn(data.day))
            TextButton(
              key: ValueKey('entry-${entry.appointment.id}'),
              onPressed: () => data.onOpen(entry),
              child: Text(entry.appointment.title),
            ),
        ],
      );
    };
    app.calendarArea.showDay(DateTime(2026, 12, 27));
    await tester.pump();
    expect(seen!.day, DateTime(2026, 12, 27));
    expect(find.text('Dentist'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('entry-dentist')));
    await tester.pump();
    expect(
      app.tabs.tabEditors.any(
        (e) => e.tab is WebworkTab && (e.tab as WebworkTab).sectionId == _cal,
      ),
      isTrue,
    );
  });

  testWidgets('S1: Boards lists every kanban section by document and draws '
      'the chosen one; the search narrows [1227]', (tester) async {
    final app = _app();
    app.areaLayout.selectArea(WebworkSectionAreaIds.boards);
    await _pump(
      tester,
      app,
      Row(
        children: [
          SizedBox(
            width: 320,
            child: WebworkSectionListPanel(
              app: app,
              kind: WebworkSectionAreaKind.boards,
              state: app.boardsArea,
            ),
          ),
          Expanded(
            child: WebworkSectionAreaPanel(
              app: app,
              kind: WebworkSectionAreaKind.boards,
              state: app.boardsArea,
            ),
          ),
        ],
      ),
    );
    expect(
      webworkAreaSections(
        app,
        WebworkSectionAreaKind.boards,
      ).map((r) => r.sectionId),
      [_board, _board2],
    );
    expect(find.text('Plan'), findsWidgets);
    final hosted = tester.widget<WebworkHostedSection>(
      find.byType(WebworkHostedSection),
    );
    expect(hosted.sectionId, _board, reason: 'the first, none chosen');
    await tester.tap(
      find.byKey(
        WebworkSectionListPanel.sectionKey(
          WebworkSectionAreaIds.boards,
          const WebworkSectionRef(_plan, _board2),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<WebworkHostedSection>(find.byType(WebworkHostedSection))
          .sectionId,
      _board2,
    );
    await tester.enterText(
      find.byKey(
        WebworkSectionListPanel.searchKey(WebworkSectionAreaIds.boards),
      ),
      'spr',
    );
    await tester.pump();
    expect(
      find.byKey(
        WebworkSectionListPanel.sectionKey(
          WebworkSectionAreaIds.boards,
          const WebworkSectionRef(_plan, _board2),
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('S2: Passwords lists only the KDBX documents\' password '
      'sections [1227]', (tester) async {
    final app = _app();
    expect(webworkAreaSections(app, WebworkSectionAreaKind.passwords), [
      const WebworkSectionRef(_vault, _login),
    ]);
    await _pump(
      tester,
      app,
      WebworkSectionListPanel(
        app: app,
        kind: WebworkSectionAreaKind.passwords,
        state: app.passwordsArea,
      ),
    );
    expect(find.text('Bank login'), findsOneWidget);
    expect(find.text('Vault'), findsOneWidget);
  });

  testWidgets('S3: Scripting lists the scripts and the run history, and '
      'carries the Scripts and Output tabs [1227]', (tester) async {
    final app = _app();
    expect(
      webworkAreaSections(
        app,
        WebworkSectionAreaKind.scripting,
      ).single.sectionId,
      _script,
    );
    final area = webworkScriptingArea(app);
    expect(area.bottomTabs.map((t) => t.id), [
      webworkScriptsTabId,
      webworkOutputTabId,
    ]);
    await _pump(tester, app, WebworkScriptRunsPanel(app: app));
    expect(find.text('No script has run in this session.'), findsOneWidget);
  });

  testWidgets('F1: the four areas are registered; the interim Boards tab is '
      'gone [1227]', (tester) async {
    final app = _app();
    final ids = [for (final a in app.areaLayout.areas) a.id];
    for (final id in [
      WebworkCalendarIds.area,
      WebworkSectionAreaIds.boards,
      WebworkSectionAreaIds.passwords,
      WebworkSectionAreaIds.scripting,
    ]) {
      expect(ids, contains(id));
    }
    final documents = app.areaLayout.areas.firstWhere(
      (a) => a.id == WebworkAreaIds.documents,
    );
    expect(documents.leftTabs.map((t) => t.id), isNot(contains('boards')));
    // An area's section is mounted only while the area is shown.
    expect(webworkAreaShown(app, WebworkSectionAreaIds.scripting), isFalse);
    app.areaLayout.selectArea(WebworkSectionAreaIds.scripting);
    expect(webworkAreaShown(app, WebworkSectionAreaIds.scripting), isTrue);
  });

  testWidgets('F2: graded none, a section area\'s search is not offered '
      '[1227]', (tester) async {
    await withAuthGrades(
      {'tom_webwork_ui.sectionAreas.searchField': TomAuthState.none},
      () async {
        final app = _app();
        await _pump(
          tester,
          app,
          WebworkSectionListPanel(
            app: app,
            kind: WebworkSectionAreaKind.boards,
            state: app.boardsArea,
          ),
        );
        expect(
          find.byKey(
            WebworkSectionListPanel.searchKey(WebworkSectionAreaIds.boards),
          ),
          findsNothing,
        );
        expect(find.text('Sprint'), findsOneWidget);
      },
    );
  });
}
