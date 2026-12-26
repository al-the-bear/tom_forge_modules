/// 06_woneb5: the right panel's Activity tab (D4 §2.10, D11 §7.3, §8.1).
///
/// What these pin, through the running shell:
///
/// - R1: the right panel has the Activity tab, its badge the unread count;
///   its harmonium holds Annotations and Notifications, pinned open together
///   or one at a time;
/// - R2: Annotations shows the D11 §8.1 panel on the active section of the
///   area on show, its empty state without one; the Collaboration tab keeps
///   only the folder index;
/// - R3: the list — Needs you pinned, filter chips, Mark all read, Clear
///   done, dismissing, day headers, many reminders as one tile;
/// - R4: the sources raise and resolve — a sync conflict, a document waiting
///   for its key, a local copy that cannot be written (urgent: the panel
///   opens once), undelivered annotations, a colleague's annotation, one on
///   a block that is gone, an appointment starting;
/// - R5: tile actions — Open goes to the anchor, Snooze resolves and raises
///   again, Retry retries the queue;
/// - R6: the list's and tiles' elements are drawn as their grades say.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeRightPanel;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = '/docs/handbook.webwork';
const idRoot = '0b5a0000-0000-4000-9000-000000000001';
const idText = '0b5a0000-0000-4000-9000-000000000002';
const idCal = '0b5a0000-0000-4000-9000-000000000003';
const me = 'gh-me';

final class MemoryStore extends TomAnnotationStoreBase {
  MemoryStore(this.scope);

  @override
  final TomAnnotationScope scope;

  int retries = 0;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retryUndelivered() async {
    retries++;
    offlineFailures.clear();
  }

  @override
  Future<void> retireSource() async {}
}

/// A script host whose every run fails.
class FailingScriptHost implements WebworkScriptHost {
  @override
  bool get isAvailable => true;

  @override
  Future<WebworkScriptResult> run(WebworkScriptRun run) async =>
      WebworkScriptResult(
        record: ScriptRunRecord.fromResolution(
          webworkResolveScriptPermissions(
            profile: ScriptProfile.full,
            settings: ScriptingPermissionSet.empty,
            document: ScriptingPermissionSet.empty,
          ),
          runId: 'run-1',
          startedAt: DateTime.now().toUtc(),
          sourceHash: 'hash',
          status: ScriptRunStatus.failed,
          elapsed: const Duration(milliseconds: 7),
        ),
        error: WebworkScriptError('boom', kind: 'runtime'),
      );

  @override
  Future<WebworkScriptAnalysis> analyze(WebworkScriptSource source) async =>
      WebworkScriptAnalysis.clean;
}

class FailingMedium extends TomMemoryBundleMedium {
  bool failing = false;

  @override
  Future<void> writeBytes(String path, Uint8List bytes) async {
    if (failing) throw StateError('disk full');
    return super.writeBytes(path, bytes);
  }
}

WebworkDocument handbook({List<CalendarAppointment> appointments = const []}) =>
    WebworkDocument.of(
      rootId: idRoot,
      sections: [
        WebworkSection(
          id: idRoot,
          headline: 'Handbook',
          type: WebworkBodyKind.container,
          children: const [
            WebworkChild(ref: WebworkRef(sectionId: idText)),
            WebworkChild(ref: WebworkRef(sectionId: idCal)),
          ],
        ),
        WebworkSection(
          id: idText,
          headline: 'Chapter 1',
          type: WebworkBodyKind.richtext,
          content: const {'text': 'body'},
        ),
        WebworkSection(
          id: idCal,
          headline: 'Team calendar',
          type: WebworkBodyKind.calendar,
          content: const WebworkCalendarCodec().contentFromAppointments(
            appointments,
          ),
        ),
      ],
    );

({WebworkAppState app, MemoryStore store}) harness({
  WebworkDocument? document,
  TomBundleMedium? copies,
}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  late MemoryStore store;
  final controller = TomAnnotationController(
    scopeFor: webworkAnnotationScopeFor,
    settings: TomCollaborationSettings(),
    identity: TomIdentity(authorId: me, displayName: 'Me'),
    createStore: (scope, backend, form) =>
        TomAnnotationStoreResult(store = MemoryStore(scope)),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
      localCopiesMedium: copies,
    ),
    keys: keys,
    annotations: controller,
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: document ?? handbook()),
    reveal: false,
  );
  return (app: app, store: store);
}

Future<void> pumpShell(WidgetTester tester, WebworkAppState app) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  await tester.runAsync(() => app.areaLayout.restore());
  await tester.pumpAndSettle();
}

WebworkNotification entry(
  String key, {
  WebworkNotificationKind kind = WebworkNotificationKind.scriptRunFailed,
  WebworkNotificationSeverity severity = WebworkNotificationSeverity.info,
  DateTime? at,
}) => WebworkNotification(
  kind: kind,
  summary: 'Entry $key',
  raisedAt: at ?? DateTime.now(),
  dedupeKey: key,
  severity: severity,
  anchors: const [
    WebworkNotificationAnchor(documentLocator: locator, itemId: idText),
  ],
);

/// Opens the Notifications section alone.
Future<void> showNotifications(WidgetTester tester, WebworkAppState app) async {
  app.revealActivity(notifications: true);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('R1: the Activity tab, its unread badge, and its harmonium of '
      'Annotations and Notifications', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    expect(find.byKey(ForgeRightPanel.tabKey(webworkActivityTabId)), findsOne);
    expect(find.byKey(ForgeRightPanel.viewKey(webworkActivityTabId)), findsOne);

    h.app.notifications.raise(entry('a'));
    h.app.notifications.raise(entry('b'));
    await tester.pumpAndSettle();
    expect(h.app.unreadNotifications.value, 2);
    expect(
      find.descendant(
        of: find.byKey(ForgeRightPanel.badgeKey(webworkActivityTabId)),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );

    // Pinned open together: both sections show.
    h.app.areaLayout.setHarmonium(
      TomAreaPanel.right,
      webworkActivityHarmonium,
      const TomHarmoniumLayout(
        open: {
          WebworkActivitySections.annotations,
          WebworkActivitySections.notifications,
        },
        pinned: {WebworkActivitySections.annotations},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WebworkActivityAnnotations), findsOneWidget);
    expect(find.byType(WebworkNotificationsPanel), findsOneWidget);
  });

  testWidgets('R2: Annotations is the panel of the active section, its empty '
      'state without one; Collaboration keeps the folder index', (
    tester,
  ) async {
    final h = harness();
    await pumpShell(tester, h.app);
    h.app.revealActivity(annotations: true);
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkActivityAnnotations.emptyKey), findsOneWidget);

    h.app.tabs.openSection(locator: locator, sectionId: idText);
    await tester.pumpAndSettle();
    final panel = tester.widget<WebworkSectionAnnotationPanel>(
      find.byType(WebworkSectionAnnotationPanel),
    );
    expect(panel.sectionId, idText);
    expect(
      const WebworkCollaborationArea().build(
        tester.element(find.byType(WebworkActivityAnnotations)),
      ),
      isA<WebworkCollaborationPanel>(),
    );
  });

  testWidgets('R3: Needs you, chips, Mark all read, Clear done, dismissing, '
      'many reminders as one tile', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final center = h.app.notifications;
    center
      ..raise(entry('info'))
      ..raise(
        entry(
          'conflict',
          kind: WebworkNotificationKind.syncConflict,
          severity: WebworkNotificationSeverity.important,
        ),
      );
    for (var i = 0; i < 3; i++) {
      center.raise(entry('r$i', kind: WebworkNotificationKind.reminderDue));
    }
    await showNotifications(tester, h.app);

    expect(find.byKey(WebworkNotificationsPanel.needsYouKey), findsOneWidget);
    expect(
      find.byKey(const Key('webwork-notifications-reminder-group')),
      findsOneWidget,
    );
    expect(find.text('3 reminders due'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(WebworkNotificationsPanel.chipKey('sync')),
    );
    await tester.tap(find.byKey(WebworkNotificationsPanel.chipKey('sync')));
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkNotificationsPanel.tileKey('conflict')), findsOne);
    expect(find.byKey(WebworkNotificationsPanel.tileKey('info')), findsNothing);
    await tester.ensureVisible(
      find.byKey(WebworkNotificationsPanel.chipKey('all')),
    );
    await tester.tap(find.byKey(WebworkNotificationsPanel.chipKey('all')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(WebworkNotificationsPanel.markAllReadKey));
    await tester.pumpAndSettle();
    expect(center.unreadCount, 0);
    expect(find.byKey(WebworkNotificationsPanel.needsYouKey), findsNothing);

    await tester.tap(
      find.byKey(WebworkNotificationsPanel.actionKey('dismiss', 'info')),
    );
    await tester.pumpAndSettle();
    expect(center.entryFor('info'), isNull);
    expect(center.history.single.dedupeKey, 'info');

    center.resolve('conflict');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WebworkNotificationsPanel.clearDoneKey));
    await tester.pumpAndSettle();
    expect(center.entryFor('conflict'), isNull);
  });

  testWidgets('R4: the sources raise and resolve their entries', (
    tester,
  ) async {
    final copies = FailingMedium();
    final h = harness(
      copies: copies,
      document: handbook(
        appointments: [
          CalendarAppointment(
            id: 'standup',
            title: 'Stand-up',
            start: DateTime.now().toUtc().add(const Duration(minutes: 5)),
            end: DateTime.now().toUtc().add(const Duration(minutes: 20)),
          ),
        ],
      ),
    );
    await pumpShell(tester, h.app);
    final app = h.app;
    final center = app.notifications;
    WebworkNotification? find_(String key) => center.entryFor(key);

    // An appointment starting within the alert lead.
    app.notificationSources.refresh();
    expect(
      center.entries.where(
        (e) => e.kind == WebworkNotificationKind.appointmentStarting,
      ),
      hasLength(1),
    );

    // A sync conflict, until it is resolved.
    app.sync.recordConflicts(locator, [
      TomMergeConflict<WebworkSection>(
        key: idText,
        base: null,
        ours: WebworkSection(
          id: idText,
          headline: 'Chapter 1',
          type: WebworkBodyKind.richtext,
        ),
        theirs: WebworkSection(
          id: idText,
          headline: 'Chapter one',
          type: WebworkBodyKind.richtext,
        ),
        chosen: WebworkSection(
          id: idText,
          headline: 'Chapter one',
          type: WebworkBodyKind.richtext,
        ),
      ),
    ]);
    await tester.pump();
    final conflict = WebworkNotificationKeys.syncConflict(locator);
    expect(find_(conflict)?.kind, WebworkNotificationKind.syncConflict);
    await tester.runAsync(() => app.sync.untrack(locator));
    await tester.pump();
    expect(find_(conflict)?.state, WebworkNotificationState.done);

    // A document waiting for its key.
    app.tabs.lockedDocuments.add('/docs/vault.webwork.kdbx');
    app.notificationSources.refresh();
    final key = WebworkNotificationKeys.keyNeeded('/docs/vault.webwork.kdbx');
    expect(find_(key)?.data['setup'], WebworkSetupKinds.key);

    // A local copy that cannot be written: urgent, the panel opens once.
    app.areaLayout.toggleRightPanel();
    await tester.pumpAndSettle();
    expect(app.areaLayout.isRightShown, isFalse);
    copies.failing = true;
    app.workspace.documents[locator]!.updateHeadline(idText, 'Changed');
    await tester.runAsync(() => app.autosave!.writeNow(locator));
    await tester.pumpAndSettle();
    final local = WebworkNotificationKeys.localCopy(locator);
    expect(find_(local)?.severity, WebworkNotificationSeverity.urgent);
    expect(app.areaLayout.isRightShown, isTrue);
    expect(app.areaLayout.rightPanel.frontTabId, webworkActivityTabId);

    // Undelivered annotations, until the queue is delivered.
    final store = h.store;
    store.offlineFailures[idText] = StateError('offline');
    app.annotations!.notifyListeners();
    final undelivered = WebworkNotificationKeys.undelivered(store.scope.folder);
    expect(find_(undelivered)?.data['folder'], store.scope.folder);
    await tester.runAsync(() => store.retryUndelivered());
    app.annotations!.notifyListeners();
    expect(find_(undelivered)?.state, WebworkNotificationState.done);

    // A colleague's comment arrives; one arrives on a block that is gone.
    final now = DateTime.utc(2026, 12, 26, 12);
    await tester.runAsync(() async {
      await store.addComment(
        idText,
        TomComment(id: 'c1', created: now, author: 'gh-colleague', body: 'Hi'),
      );
      await store.addComment(
        idText,
        TomComment(
          id: 'c2',
          created: now,
          author: 'gh-colleague',
          body: 'On a gone block',
          blockId: 'gone-block',
        ),
      );
      await store.addComment(
        idText,
        TomComment(id: 'c3', created: now, author: me, body: 'Mine'),
      );
    });
    app.annotations!.notifyListeners();
    expect(
      find_(WebworkNotificationKeys.team(store.scope.folder, 'c1'))?.kind,
      WebworkNotificationKind.teamAnnotation,
    );
    expect(
      find_(WebworkNotificationKeys.anchorLost(store.scope.folder, 'c2'))?.kind,
      WebworkNotificationKind.annotationAnchorLost,
    );
    expect(
      find_(WebworkNotificationKeys.team(store.scope.folder, 'c3')),
      isNull,
      reason: 'my own comment is no news',
    );
  });

  testWidgets('R5: Open goes to the anchor, Snooze raises again, Retry '
      'retries the queue', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final center = h.app.notifications;
    center.raise(
      entry('appointment', kind: WebworkNotificationKind.appointmentStarting),
    );
    await showNotifications(tester, h.app);

    await tester.tap(
      find.byKey(WebworkNotificationsPanel.actionKey('open', 'appointment')),
    );
    await tester.pumpAndSettle();
    expect(h.app.tabs.activeTab?.sectionId, idText);

    await showNotifications(tester, h.app);
    await tester.tap(
      find.byKey(WebworkNotificationsPanel.actionKey('snooze', 'appointment')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('webwork-notification-snooze-5m')),
    );
    await tester.pumpAndSettle();
    expect(
      center.entryFor('appointment')?.state,
      WebworkNotificationState.done,
    );
    await tester.pump(const Duration(minutes: 5));
    expect(
      center.entryFor('appointment')?.state,
      WebworkNotificationState.unread,
      reason: 'raised again after the snooze',
    );

    h.store.offlineFailures[idText] = StateError('offline');
    h.app.annotations!.notifyListeners();
    await tester.pumpAndSettle();
    final undelivered = WebworkNotificationKeys.undelivered(
      h.store.scope.folder,
    );
    await tester.tap(
      find.byKey(WebworkNotificationsPanel.actionKey('retry', undelivered)),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(h.store.retries, 1);
  });

  testWidgets('R6: an action graded none is left out, one graded disabled '
      'does nothing', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.actions.dismissNotificationAction': TomAuthState.none,
        'tom_webwork_ui.actions.markAllReadAction': TomAuthState.disabled,
      },
      () async {
        final h = harness();
        await pumpShell(tester, h.app);
        h.app.notifications.raise(entry('a'));
        await showNotifications(tester, h.app);
        expect(
          find.byKey(WebworkNotificationsPanel.actionKey('dismiss', 'a')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(WebworkNotificationsPanel.markAllReadKey),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(h.app.notifications.unreadCount, 1);
      },
    );
  });

  testWidgets('R7: a script run that finished with errors raises its entry, '
      'with Show output', (tester) async {
    const idScript = '0b5a0000-0000-4000-9000-000000000009';
    final keys = WebworkKeyController(
      provider: TomKdbxKeyProvider(),
      store: TomInMemoryKeyStore(),
    );
    final document = WebworkDocument.of(
      rootId: idRoot,
      sections: [
        WebworkSection(
          id: idRoot,
          headline: 'Handbook',
          type: WebworkBodyKind.container,
          children: const [WebworkChild(ref: WebworkRef(sectionId: idScript))],
        ),
        WebworkSection(
          id: idScript,
          headline: 'Report script',
          type: WebworkBodyKind.script,
          content: const {'language': 'dart', 'source': 'void main() {}'},
        ),
      ],
    );
    final app = WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
      keys: keys,
      scripts: WebworkScriptController(host: FailingScriptHost()),
    );
    addTearDown(app.dispose);
    app.workspace.openDocument(
      WebworkOpenDocument(locator: locator, document: document),
      reveal: false,
    );
    await tester.runAsync(
      () => app.scripts.run(
        document: document,
        locator: locator,
        section: document.sections[idScript]!,
      ),
    );
    final failed = app.notifications.entries.singleWhere(
      (e) => e.kind == WebworkNotificationKind.scriptRunFailed,
    );
    expect(failed.summary, contains('Report script'));
    expect(failed.anchors.single.itemId, idScript);
    expect(webworkNotificationActions(app, failed).map((a) => a.id), [
      'open',
      'output',
      'dismiss',
    ]);
  });
}
