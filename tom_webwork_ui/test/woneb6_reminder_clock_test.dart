/// 07_woneb6 — the reminder clock (D8 §11.2, D4 §2.10): `tom_todo_model`'s
/// rules over the loaded stores.
///
/// - K1: an item due today rings at the date-only time: recorded in the
///   document (`due_reminded`), raised once as a reminder entry;
/// - K2: Complete completes it and resolves the entry; a repeated item waits
///   and comes back when due;
/// - K3: Snooze writes `snoozed_until` and rings again after the step;
/// - K4: a read-only home: raised with the reason, Complete and Snooze
///   refused, nothing written;
/// - K5: a todo file rings through `due` and the default time, `due_reminded`
///   written into the file, its layout kept;
/// - K6: a list switched off rings nothing; the nearest moments for a
///   bounded schedule;
/// - K7: a parent asks about its open subtasks;
/// - K8: three or more reminders at once ring as one system notification.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb6_system_notifications_test.dart' as w6;

const _locator = '/docs/chores.webwork';
const _root = '0b5c0000-0000-4000-9000-000000000001';
const _list = '0b5c0000-0000-4000-9000-000000000003';
const _file = '/work/garden.todo.yaml';

DateTime _l(int d, [int h = 0, int m = 0]) => DateTime(2026, 12, d, h, m);

/// The session clock's instant: Complete and Snooze read it.
DateTime _now = _l(27, 12);

/// A session with one document holding a list of [items].
WebworkAppState _app(List<TomItem> items) {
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
  app.workspace.openDocument(
    WebworkOpenDocument(
      locator: _locator,
      document: WebworkDocument.of(
        rootId: _root,
        sections: [
          WebworkSection(
            id: _root,
            headline: 'Home',
            type: WebworkBodyKind.container,
            children: const [WebworkChild(ref: WebworkRef(sectionId: _list))],
          ),
          WebworkSection(
            id: _list,
            headline: 'Chores',
            type: WebworkBodyKind.list,
            children: webworkInlineItems(items),
          ),
        ],
      ),
    ),
    reveal: false,
  );
  return app;
}

String _key(String id) => 'reminder:doc:$_locator#$id';

TomItem _doc(WebworkAppState app, String id) =>
    app.workspace.documents[_locator]!.item(id)!;

void main() {
  setUp(() => _now = _l(27, 12));

  test('K1: an item due today rings at the date-only time, recorded and '
      'raised once [1227]', () async {
    final app = _app([
      TomItem(id: 'water', headline: 'Water', due: DateTime.utc(2026, 12, 27)),
    ]);
    app.notificationSettings.value = const WebworkNotificationSettings(
      dateOnlyTime: 7 * 60,
    );
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _l(27, 6, 59));
    expect(app.notifications.entryFor(_key('water')), isNull);
    await clock.check(now: _l(27, 7));
    final entry = app.notifications.entryFor(_key('water'))!;
    expect(entry.kind, WebworkNotificationKind.reminderDue);
    expect(entry.summary, 'Water');
    expect(entry.origin, WebworkNotificationOrigin.derived);
    expect(entry.anchors.single.itemId, 'water');
    expect(_doc(app, 'water').workflow!.dueReminded, isNotNull);
    expect(app.workspace.isDirty(_locator), isTrue, reason: 'an edit');
    await clock.check(now: _l(27, 8));
    expect(
      app.notifications.entries.where((e) => e.dedupeKey == _key('water')),
      hasLength(1),
    );
  });

  test('K2: Complete completes and resolves; a repeated item waits and '
      'comes back [1227]', () async {
    final app = _app([
      TomItem(id: 'water', headline: 'Water', due: DateTime.utc(2026, 12, 27)),
      TomItem(
        id: 'feed',
        headline: 'Feed the cat',
        due: DateTime.utc(2026, 12, 27),
        repeat: TomTodoRepeat(rule: TomTodoRepeatRule.daily, time: '09:00'),
      ),
    ]);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _l(27, 10));
    await clock.complete(app.notifications.entryFor(_key('water'))!);
    expect(_doc(app, 'water').status, TomTodoStatus.completed);
    expect(app.notifications.entryFor(_key('water'))!.isOpen, isFalse);

    await clock.complete(app.notifications.entryFor(_key('feed'))!);
    final feed = _doc(app, 'feed');
    expect(feed.status, TomTodoStatus.waitingForRepeat);
    expect(feed.repeatCount, 1);
    expect(feed.nextRepeat, isNotNull);
    final next = tomParseMoment(feed.nextRepeat)!;
    await clock.check(now: next.subtract(const Duration(minutes: 1)));
    expect(_doc(app, 'feed').status, TomTodoStatus.waitingForRepeat);
    await clock.check(now: next);
    expect(_doc(app, 'feed').status, TomTodoStatus.notStarted);
  });

  test('K3: Snooze writes snoozed_until and rings again after the step '
      '[1227]', () async {
    final app = _app([
      TomItem(
        id: 'call',
        headline: 'Call Ada',
        reminders: [TomItemReminder(at: tomFormatMoment(_l(27, 9)))],
      ),
    ]);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _now = _l(27, 9));
    expect(_doc(app, 'call').reminders.single.acknowledged, isNotNull);
    await clock.snooze(app.notifications.entryFor(_key('call'))!, '5m');
    final entry = _doc(app, 'call').reminders.single;
    expect(entry.acknowledged, isNull);
    final until = tomParseMoment(entry.snoozedUntil)!;
    expect(app.notifications.entryFor(_key('call'))!.isOpen, isFalse);
    await clock.check(now: until.subtract(const Duration(seconds: 30)));
    expect(app.notifications.entryFor(_key('call'))!.isOpen, isFalse);
    await clock.check(now: until);
    expect(app.notifications.entryFor(_key('call'))!.isOpen, isTrue);
  });

  test('K4: a read-only home: raised with the reason, Complete and Snooze '
      'refused, nothing written [1227]', () async {
    final app = _app([
      TomItem(id: 'water', headline: 'Water', due: DateTime.utc(2026, 12, 27)),
    ]);
    app.setReadOnly(_locator, true);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _l(27, 10));
    final entry = app.notifications.entryFor(_key('water'))!;
    expect(entry.data[WebworkReminderData.readOnly], contains('read-only'));
    expect(entry.summary, startsWith('Water — '));
    await clock.complete(entry);
    await clock.snooze(entry, '5m');
    final item = _doc(app, 'water');
    expect(item.status, TomTodoStatus.notStarted);
    expect(item.workflow?.dueReminded, isNull);
    expect(item.reminders, isEmpty);
  });

  test('K5: a todo file rings through due and the default time, '
      'due_reminded written into the file [1227]', () async {
    final app = _app(const []);
    final text = TomMemoryTodoFileText('''# The garden.
todos:
  - id: gx1_aa-prune
    title: Prune the roses   # in winter
    status: not-started
    due: 2026-12-27
''');
    app.todoFileStores.set(_file, TomTodoFileStore(storeId: _file, text: text));
    // The gathering reads the store first.
    app.gathering;
    for (var i = 0; i < 5 && app.gathering.storeEntries.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _l(27, 9));
    expect(
      app.notifications.entryFor('reminder:file:$_file#gx1_aa-prune'),
      isNotNull,
    );
    expect(text.text, contains('due_reminded: '));
    expect(text.text, contains('# in winter'));
    expect(text.text, contains('# The garden.'));
  });

  test('K6: a list switched off rings nothing; the nearest moments '
      '[1227]', () async {
    final app = _app([
      for (var i = 0; i < 5; i++)
        TomItem(
          id: 'r$i',
          headline: 'R$i',
          reminders: [TomItemReminder(at: tomFormatMoment(_l(28, 8 + i)))],
        ),
    ]);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    final upcoming = clock.upcoming(now: _l(27, 12), limit: 3);
    expect(
      [for (final (key, _) in upcoming) key],
      ['doc:$_locator#r0', 'doc:$_locator#r1', 'doc:$_locator#r2'],
    );
    app.notificationSettings.value = const WebworkNotificationSettings(
      lists: {_list: false},
    );
    expect(clock.upcoming(now: _l(27, 12)), isEmpty);
    await clock.check(now: _l(29));
    expect(app.notifications.entryFor(_key('r0')), isNull);
  });

  test('K7: a parent asks about its open subtasks before it completes '
      '[1227]', () async {
    final sub = TomItem(id: 'fill', headline: 'Fill the can');
    final parent = TomItem(
      id: 'water',
      headline: 'Water',
      due: DateTime.utc(2026, 12, 27),
    )..container = TomItemContainer(children: [TomItemInline(sub)]);
    final app = _app([parent]);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    final asked = <int>[];
    clock.askSubtasks = (count) async {
      asked.add(count);
      return true;
    };
    await clock.check(now: _l(27, 10));
    await clock.complete(app.notifications.entryFor(_key('water'))!);
    expect(asked, [1]);
    expect(_doc(app, 'water').status, TomTodoStatus.completed);
    expect(_doc(app, 'fill').status, TomTodoStatus.completed);

    // Cancelled: nothing completes.
    final app2 = _app([
      TomItem(id: 'water', headline: 'Water', due: DateTime.utc(2026, 12, 27))
        ..container = TomItemContainer(
          children: [TomItemInline(TomItem(id: 'fill', headline: 'Fill'))],
        ),
    ]);
    final clock2 = WebworkReminderClock(app2)..askSubtasks = (_) async => null;
    addTearDown(clock2.dispose);
    await clock2.check(now: _l(27, 10));
    await clock2.complete(app2.notifications.entryFor(_key('water'))!);
    expect(_doc(app2, 'water').status, TomTodoStatus.notStarted);
  });

  test('K8: three or more reminders at once ring as one system '
      'notification [1227]', () async {
    final app = _app([
      for (var i = 0; i < 3; i++)
        TomItem(id: 'g$i', headline: 'G$i', due: DateTime.utc(2026, 12, 27)),
    ]);
    final notifier = w6.RecordingNotifier();
    await app.bindSystemNotifier(notifier);
    final clock = WebworkReminderClock(app);
    addTearDown(clock.dispose);
    await clock.check(now: _l(27, 10));
    await Future<void>.delayed(Duration.zero);
    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.body, '3 reminders due');
    // Done one by one: the grouped notification goes with the last.
    await clock.complete(app.notifications.entryFor(_key('g0'))!);
    await clock.complete(app.notifications.entryFor(_key('g1'))!);
    expect(notifier.cancelled, isEmpty);
    await clock.complete(app.notifications.entryFor(_key('g2'))!);
    expect(notifier.cancelled, hasLength(1));
  });

  test('K9: startReminderClock makes the clock the reminder actions '
      '[1227]', () async {
    final app = _app(const []);
    final clock = app.startReminderClock();
    expect(app.reminderActions, same(clock));
    expect(app.startReminderClock(), same(clock));
  });
}
