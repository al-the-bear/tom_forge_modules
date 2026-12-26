/// 06_woneb16 — how long before an appointment its notification comes
/// (D4 §2.10, D9 §2).
///
/// - U1: an appointment without alerts of its own rings at the
///   `notifications` group's `appointmentAlerts` (10 minutes by default);
/// - U2: an appointment's own alerts ring each in turn, in minutes, hours or
///   days, and a later one replaces the one before it;
/// - U3: no alerts — an appointment's own empty list, or an empty default —
///   ring nothing, and the default the setting holds is the one that rings;
/// - U4: a repeated appointment rings before the occurrence that comes next;
/// - U5: the default alerts are a setting of the Notifications page,
///   refused past five.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _locator = '/docs/meetings.webwork';
const _idRoot = '0b5a0000-0000-4000-9000-0000000016a1';
const _idCal = '0b5a0000-0000-4000-9000-0000000016a2';

final _start = DateTime.utc(2026, 12, 28, 9);

CalendarAlertLead _m(int n) => CalendarAlertLead(n, CalendarAlertUnit.minutes);
CalendarAlertLead _h(int n) => CalendarAlertLead(n, CalendarAlertUnit.hours);
CalendarAlertLead _d(int n) => CalendarAlertLead(n, CalendarAlertUnit.days);

/// A session over one document holding [appointments], on a clock the test
/// moves.
class _Session {
  _Session(List<CalendarAppointment> appointments) {
    final keys = WebworkKeyController(
      provider: TomKdbxKeyProvider(),
      store: TomInMemoryKeyStore(),
    );
    app = WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(
        keys: keys,
        backends: [TomMemoryStorage(TomMemoryRemote())],
      ),
      keys: keys,
      clock: CalendarClock(now: () => now, frame: CalendarTimeFrame.utc),
    );
    app.workspace.openDocument(
      WebworkOpenDocument(
        locator: _locator,
        document: WebworkDocument.of(
          rootId: _idRoot,
          sections: [
            WebworkSection(
              id: _idRoot,
              headline: 'Meetings',
              type: WebworkBodyKind.container,
              children: const [
                WebworkChild(ref: WebworkRef(sectionId: _idCal)),
              ],
            ),
            WebworkSection(
              id: _idCal,
              headline: 'Team calendar',
              type: WebworkBodyKind.calendar,
              content: const WebworkCalendarCodec().contentFromAppointments(
                appointments,
              ),
            ),
          ],
        ),
      ),
      reveal: false,
    );
  }

  late final WebworkAppState app;
  DateTime now = DateTime.utc(2026, 12, 20);

  /// The open appointment entries after the clock moved to [at].
  List<WebworkNotification> at(DateTime at) {
    now = at;
    app.notificationSources.refresh();
    return [
      for (final e in app.notifications.entries)
        if (e.kind == WebworkNotificationKind.appointmentStarting && e.isOpen)
          e,
    ];
  }

  String key(String id, DateTime start, CalendarAlertLead lead) =>
      WebworkNotificationKeys.appointmentAlert(_locator, id, start, lead);
}

CalendarAppointment _planning({List<CalendarAlertLead>? alerts}) =>
    CalendarAppointment(
      id: 'planning',
      title: 'Planning',
      start: _start,
      end: _start.add(const Duration(hours: 1)),
      alerts: alerts,
    );

void main() {
  setUp(() => PackageTexts.load('tom_webwork_ui').install());

  testWidgets('U1: without alerts of its own it rings 10 minutes before, as '
      'the setting says [1226]', (tester) async {
    final s = _Session([_planning()]);
    addTearDown(s.app.dispose);

    expect(s.at(_start.subtract(const Duration(minutes: 11))), isEmpty);
    final rung = s.at(_start.subtract(const Duration(minutes: 10)));
    expect(rung.single.dedupeKey, s.key('planning', _start, _m(10)));
    expect(rung.single.summary, '"Planning" starts in 10 min.');
    expect(rung.single.data['alert'], '10m');
  });

  testWidgets('U2: its own alerts ring in turn, each replacing the one '
      'before [1226]', (tester) async {
    final s = _Session([
      _planning(alerts: [_d(1), _h(2), _m(0)]),
    ]);
    addTearDown(s.app.dispose);

    expect(s.at(_start.subtract(const Duration(days: 1, minutes: 1))), isEmpty);
    var rung = s.at(_start.subtract(const Duration(days: 1)));
    expect(rung.single.dedupeKey, s.key('planning', _start, _d(1)));
    expect(rung.single.summary, '"Planning" starts in 24 h.');

    rung = s.at(_start.subtract(const Duration(hours: 2)));
    expect(rung.single.dedupeKey, s.key('planning', _start, _h(2)));
    expect(
      s.app.notifications.entryFor(s.key('planning', _start, _d(1)))?.state,
      isNot(WebworkNotificationState.unread),
      reason: 'the day-before alert is replaced, not left beside it',
    );
    expect(rung.single.summary, '"Planning" starts in 2 h.');

    rung = s.at(_start);
    expect(rung.single.dedupeKey, s.key('planning', _start, _m(0)));
    expect(rung.single.summary, '"Planning" starts now.');
  });

  testWidgets('U2b: days are counted in the sentence [1226]', (tester) async {
    final s = _Session([
      _planning(alerts: [_d(3)]),
    ]);
    addTearDown(s.app.dispose);
    final rung = s.at(_start.subtract(const Duration(days: 3)));
    expect(rung.single.summary, '"Planning" starts in 3 days.');
  });

  testWidgets('U3: an appointment\'s own empty alerts ring nothing [1226]', (
    tester,
  ) async {
    final s = _Session([
      _planning(),
      CalendarAppointment(
        id: 'focus',
        title: 'Focus',
        start: _start,
        end: _start.add(const Duration(hours: 2)),
        alerts: const [],
      ),
    ]);
    addTearDown(s.app.dispose);

    final rung = s.at(_start.subtract(const Duration(minutes: 5)));
    expect([for (final e in rung) e.data['appointment']], ['planning']);
    expect(s.at(_start), hasLength(1), reason: 'Focus never rings');
  });

  testWidgets('U3b: an empty default rings no appointment without its own '
      '[1226]', (tester) async {
    final s = _Session([_planning()]);
    addTearDown(s.app.dispose);
    s.app.notificationSettings.value = WebworkNotificationSettings.fromMap({
      'appointmentAlerts': <String>[],
    });
    expect(s.at(_start.subtract(const Duration(minutes: 1))), isEmpty);
  });

  testWidgets('U3c: the default the setting holds is the one that rings '
      '[1226]', (tester) async {
    final s = _Session([_planning()]);
    addTearDown(s.app.dispose);
    s.app.notificationSettings.value = WebworkNotificationSettings.fromMap({
      'appointmentAlerts': ['30m'],
    });
    expect(s.at(_start.subtract(const Duration(minutes: 31))), isEmpty);
    final rung = s.at(_start.subtract(const Duration(minutes: 30)));
    expect(rung.single.dedupeKey, s.key('planning', _start, _m(30)));
  });

  testWidgets('U4: a repeated appointment rings before its next occurrence '
      '[1226]', (tester) async {
    final s = _Session([
      CalendarAppointment(
        id: 'weekly',
        title: 'Weekly',
        start: _start,
        end: _start.add(const Duration(hours: 1)),
        recurrence: 'FREQ=WEEKLY',
        alerts: [_d(1)],
      ),
    ]);
    addTearDown(s.app.dispose);
    final second = _start.add(const Duration(days: 7));
    final rung = s.at(second.subtract(const Duration(hours: 20)));
    expect(rung.single.dedupeKey, s.key('weekly', second, _d(1)));
  });

  test('U5: the default alerts are a setting of the Notifications page, '
      'refused past five [1226]', () {
    final setting = WebworkNotificationConfiguration.description.sections
        .expand((section) => section.groups)
        .expand((group) => group.settings)
        .whereType<WebworkAppointmentAlertsSetting>()
        .single;
    expect(setting.id, 'appointmentAlerts');
    expect(setting.defaultValue, ['10m']);
    expect(setting.storage.path, ['appointmentAlerts']);
    expect(setting.validate(['10m', '2h', '1d']), isNull);
    expect(setting.validate(['10s']), isNotNull);
    expect(
      setting.validate(['1m', '2m', '3m', '4m', '5m', '6m'])?.key,
      'configuration.webworkNotificationsPanel.appointmentAlertsLimitMessage.text',
    );
  });
}
