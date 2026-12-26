/// 06_woneb6: system notifications (D4 §2.10, "Outside the window").
///
/// What these pin, over a recording notifier:
///
/// - S1: a raised appointment rings once with its snooze steps, Open and
///   Dismiss; a reminder with Complete, its steps and Open; ending the entry
///   takes the notification away;
/// - S2: it rings in the panel only when its source is off for system
///   notifications, within quiet hours, without permission, or when it is
///   no reminder or appointment;
/// - S3: an entry anchored in an encrypted document shows only its kind;
/// - S4: the responses — Open goes to the anchor, a snooze step snoozes,
///   Dismiss dismisses, Complete and a reminder's snooze go to the reminder
///   actions;
/// - S5: the panel offers to ask for permission while it can be asked;
/// - S6: the actions follow the grades, where they are shown and when they
///   run.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = '/docs/handbook.webwork';
const vault = '/docs/vault.webwork.kdbx';
const idRoot = '0b5b0000-0000-4000-9000-000000000001';
const idText = '0b5b0000-0000-4000-9000-000000000002';

/// Records what the shell asks of the platform.
class RecordingNotifier implements WebworkSystemNotifier {
  RecordingNotifier([this.answer = WebworkSystemPermission.granted]);

  WebworkSystemPermission answer;
  WebworkSystemPermission afterRequest = WebworkSystemPermission.granted;
  List<WebworkSystemNotificationCategory> categories = const [];
  WebworkSystemNotificationResponse? onResponse;
  final shown = <WebworkSystemNotificationRequest>[];
  final cancelled = <int>[];
  int requests = 0;

  @override
  Future<WebworkSystemPermission> start({
    required List<WebworkSystemNotificationCategory> categories,
    required WebworkSystemNotificationResponse onResponse,
  }) async {
    this.categories = categories;
    this.onResponse = onResponse;
    return answer;
  }

  @override
  Future<WebworkSystemPermission> requestPermission() async {
    requests++;
    return afterRequest;
  }

  @override
  Future<void> show(WebworkSystemNotificationRequest request) async =>
      shown.add(request);

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

/// Records what a reminder's actions are asked to do.
class RecordingReminderActions implements WebworkReminderActions {
  final completed = <String>[];
  final snoozed = <(String, String)>[];

  @override
  Future<void> complete(WebworkNotification entry) async =>
      completed.add(entry.dedupeKey);

  @override
  Future<void> snooze(WebworkNotification entry, String step) async =>
      snoozed.add((entry.dedupeKey, step));
}

WebworkAppState newApp() {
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
  );
  app.workspace.openDocument(
    WebworkOpenDocument(
      locator: locator,
      document: WebworkDocument.of(
        rootId: idRoot,
        sections: [
          WebworkSection(
            id: idRoot,
            headline: 'Handbook',
            type: WebworkBodyKind.container,
            children: const [WebworkChild(ref: WebworkRef(sectionId: idText))],
          ),
          WebworkSection(
            id: idText,
            headline: 'Intro',
            type: WebworkBodyKind.richtext,
          ),
        ],
      ),
    ),
    reveal: false,
  );
  return app;
}

WebworkNotification entry(
  String key, {
  WebworkNotificationKind kind = WebworkNotificationKind.appointmentStarting,
  String document = locator,
}) => WebworkNotification(
  kind: kind,
  summary: 'Standup in 10 minutes',
  raisedAt: DateTime.now(),
  dedupeKey: key,
  severity: WebworkNotificationSeverity.important,
  anchors: [
    WebworkNotificationAnchor(documentLocator: document, itemId: idText),
  ],
);

Future<(WebworkAppState, RecordingNotifier)> bound([
  WebworkSystemPermission answer = WebworkSystemPermission.granted,
]) async {
  final app = newApp();
  addTearDown(app.dispose);
  final notifier = RecordingNotifier(answer);
  await app.bindSystemNotifier(notifier);
  return (app, notifier);
}

List<String> actionIds(WebworkSystemNotificationCategory category) => [
  for (final action in category.actions) action.id,
];

void main() {
  test('S1: an appointment rings once with its actions; a reminder with '
      'Complete; ending the entry takes it away', () async {
    final (app, notifier) = await bound();
    app.notifications.raise(entry('appt'));
    // Raised again under its key (the minute timer): no second ring.
    app.notifications.raise(entry('appt'));
    await pumpEventQueue();
    expect(notifier.shown, hasLength(1));
    final shown = notifier.shown.single;
    expect(shown.body, 'Standup in 10 minutes');
    expect(shown.title, 'Webwork');
    expect(shown.payload, 'appt');
    expect(shown.id, WebworkSystemNotifications.idOf('appt'));
    expect(actionIds(shown.category), [
      'snooze:0',
      'snooze:1',
      'snooze:2',
      'open',
      'dismiss',
    ]);
    expect(
      [for (final a in shown.category.actions) a.label],
      ['For 5m', 'For 1h', 'Until tomorrow', 'Open', 'Dismiss'],
    );

    app.notifications.raise(
      entry('due', kind: WebworkNotificationKind.reminderDue),
    );
    await pumpEventQueue();
    expect(actionIds(notifier.shown.last.category), [
      'complete',
      'snooze:0',
      'snooze:1',
      'snooze:2',
      'open',
    ]);
    // The categories registered at start are the same sets.
    expect(notifier.categories.map((c) => c.id), ['reminder', 'appointment']);

    app.notifications.resolve('appt');
    app.notifications.dismiss('due');
    await pumpEventQueue();
    expect(notifier.cancelled, [
      WebworkSystemNotifications.idOf('appt'),
      WebworkSystemNotifications.idOf('due'),
    ]);
  });

  test('S2: the panel only — source off, quiet hours, no permission, not a '
      'reminder or appointment', () async {
    final (app, notifier) = await bound();
    app.notifications.raise(
      entry('script', kind: WebworkNotificationKind.scriptRunFailed),
    );
    app.notificationSettings.value = const WebworkNotificationSettings(
      sources: {
        WebworkNotificationSource.calendar: WebworkNotificationSourceSetting(
          panel: true,
          system: false,
        ),
      },
    );
    app.notifications.raise(entry('off'));
    final now = DateTime.now();
    final minute = now.hour * 60 + now.minute;
    app.notificationSettings.value = WebworkNotificationSettings(
      quietHours: WebworkQuietHours(from: minute, to: (minute + 60) % 1440),
    );
    app.notifications.raise(entry('quiet'));
    await pumpEventQueue();
    expect(notifier.shown, isEmpty);
    // Each is still in the panel.
    expect(
      app.notifications.entries.map((e) => e.dedupeKey),
      containsAll(['script', 'off', 'quiet']),
    );

    final (app2, notifier2) = await bound(WebworkSystemPermission.prompt);
    app2.notifications.raise(entry('asked'));
    await pumpEventQueue();
    expect(notifier2.shown, isEmpty);
  });

  test('S3: an encrypted document\'s entry shows only its kind', () async {
    final (app, notifier) = await bound();
    app.notifications.raise(entry('secret', document: vault));
    app.notifications.raise(
      entry(
        'secret-due',
        document: vault,
        kind: WebworkNotificationKind.reminderDue,
      ),
    );
    await pumpEventQueue();
    expect(notifier.shown.map((r) => r.body), [
      'An appointment is starting',
      'A reminder is due',
    ]);
  });

  test(
    'S4: Open, snooze, Dismiss, Complete and a reminder\'s snooze',
    () async {
      final (app, notifier) = await bound();
      final respond = notifier.onResponse!;

      app.notifications.raise(entry('open'));
      respond('open', null);
      expect(app.tabs.activeTab?.sectionId, idText);

      app.notifications.raise(entry('snooze'));
      respond('snooze', 'snooze:1');
      expect(app.notifications.entryFor('snooze')?.isOpen ?? false, isFalse);

      app.notifications.raise(entry('dismiss'));
      respond('dismiss', 'dismiss');
      expect(app.notifications.entryFor('dismiss')?.isOpen ?? false, isFalse);

      // Without the reminder clock, Complete shows the panel.
      app.notifications.raise(
        entry('due', kind: WebworkNotificationKind.reminderDue),
      );
      respond('due', 'complete');
      expect(app.areaLayout.isRightShown, isTrue);

      final actions = RecordingReminderActions();
      app.reminderActions = actions;
      respond('due', 'complete');
      respond('due', 'snooze:2');
      expect(actions.completed, ['due']);
      expect(actions.snoozed, [('due', 'tomorrow')]);

      // A gone entry, an unknown action, a step out of range: nothing.
      respond('gone', 'open');
      respond('due', 'snooze:9');
      respond('due', 'bogus');
      expect(actions.snoozed, hasLength(1));
    },
  );

  testWidgets('S5: the panel asks for permission while it can be asked', (
    tester,
  ) async {
    final app = newApp();
    addTearDown(app.dispose);
    final notifier = RecordingNotifier(WebworkSystemPermission.prompt);
    await tester.runAsync(() => app.bindSystemNotifier(notifier));
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: WebworkAppScope(
          state: app,
          child: const Scaffold(body: SafeArea(child: WebworkShell())),
        ),
      ),
    );
    app.revealActivity(notifications: true);
    await tester.pumpAndSettle();

    final allow = find.byKey(WebworkNotificationsPanel.allowSystemKey);
    expect(allow, findsOneWidget);
    await tester.tap(allow);
    await tester.pumpAndSettle();
    expect(notifier.requests, 1);
    expect(
      app.systemNotifications!.permission.value,
      isNot(WebworkSystemPermission.prompt),
    );
    expect(allow, findsNothing);
  });

  testWidgets('S6: the actions follow their grades', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.actions.snoozeAction': TomAuthState.none,
        'tom_webwork_ui.actions.dismissNotificationAction':
            TomAuthState.disabled,
        'tom_webwork_ui.actions.allowSystemNotificationsAction':
            TomAuthState.disabled,
      },
      () async {
        final app = newApp();
        addTearDown(app.dispose);
        final notifier = RecordingNotifier(WebworkSystemPermission.prompt);
        await tester.runAsync(() => app.bindSystemNotifier(notifier));
        // Shown: an action the grade does not let run is left out.
        expect(actionIds(notifier.categories.last), ['open']);
        // Run: refused there too.
        app.notifications.raise(entry('appt'));
        notifier.onResponse!('appt', 'dismiss');
        notifier.onResponse!('appt', 'snooze:0');
        expect(app.notifications.entryFor('appt')!.isOpen, isTrue);

        // The panel's button is drawn disabled and does nothing.
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: WebworkAppScope(
              state: app,
              child: const Scaffold(body: SafeArea(child: WebworkShell())),
            ),
          ),
        );
        app.revealActivity(notifications: true);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(WebworkNotificationsPanel.allowSystemKey),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(notifier.requests, 0);
      },
    );
  });
}
