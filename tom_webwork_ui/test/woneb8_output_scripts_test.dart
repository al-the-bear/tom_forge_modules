/// 06_woneb8: Output and the Scripts tab (D4 §2.11, D33 §5.4).
///
/// - O1: a channel keeps its newest lines within its bound, lines or bytes,
///   and says from when it holds text;
/// - O2: the session log forwards to the root's sink and keeps the ring;
/// - O3: Output's channels — Webwork with its level and operation filters,
///   Sync and AI transport narrower, Scripts one entry per run — copyable,
///   with *Open log file* where a file exists, bounded by `outputBounds`;
/// - S1: the Scripts tab lists the script sections and the runs, the user's
///   and an agent's; Run starts one and shows it; a run's result is shown in
///   full, Cancel ends the user's run;
/// - S2: the section keeps one line of state with *Show result*, which opens
///   the tab on its run;
/// - S3: the commands show and hide the tabs; the elements follow their
///   grades.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = '/docs/handbook.webwork';
const idRoot = '0b8a0000-0000-4000-9000-000000000001';
const idScript = '0b8a0000-0000-4000-9000-000000000002';

/// A host that answers when the test says so.
class GatedScriptHost implements WebworkScriptHost {
  Completer<WebworkScriptResult>? pending;

  @override
  bool get isAvailable => true;

  @override
  Future<WebworkScriptResult> run(WebworkScriptRun run) {
    final completer = Completer<WebworkScriptResult>();
    pending = completer;
    if (run.onOutput case final out?) {
      out(
        TomOutputLine(
          stream: TomOutputStream.stdout,
          text: 'hello from the script',
        ),
      );
    }
    unawaited(
      run.cancellation.whenCancelled.then((reason) {
        if (!completer.isCompleted) {
          completer.complete(result(ScriptRunStatus.cancelled));
        }
      }),
    );
    return completer.future;
  }

  void finish([ScriptRunStatus status = ScriptRunStatus.ok]) {
    final completer = pending!;
    pending = null;
    if (!completer.isCompleted) completer.complete(result(status));
  }

  WebworkScriptResult result(ScriptRunStatus status) => WebworkScriptResult(
    record: ScriptRunRecord.fromResolution(
      webworkResolveScriptPermissions(
        profile: ScriptProfile.full,
        settings: ScriptingPermissionSet.empty,
        document: ScriptingPermissionSet.empty,
      ),
      runId: 'run',
      startedAt: DateTime.now().toUtc(),
      sourceHash: 'hash',
      status: status,
      elapsed: const Duration(milliseconds: 420),
    ),
    value: status == ScriptRunStatus.ok ? 42 : null,
    error: status == ScriptRunStatus.ok
        ? null
        : WebworkScriptError('stopped', kind: 'cancelled'),
  );

  @override
  Future<WebworkScriptAnalysis> analyze(WebworkScriptSource source) async =>
      WebworkScriptAnalysis.clean;
}

class FakeLog implements WebworkDiagnosticsLog {
  int reveals = 0;

  @override
  String get path => '/tmp/webwork.log';

  @override
  String? get failure => null;

  @override
  TomDiagnosticLevel get level => TomDiagnosticLevel.info;

  @override
  Future<void> reveal() async => reveals++;

  @override
  Future<bool> setLevel(TomDiagnosticLevel level) async => true;
}

WebworkDocument handbook() => WebworkDocument.of(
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

({
  WebworkAppState app,
  GatedScriptHost host,
  WebworkSessionLog log,
  FakeLog file,
})
harness() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final host = GatedScriptHost();
  final log = WebworkSessionLog();
  final file = FakeLog();
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
    scripts: WebworkScriptController(host: host),
    diagnostics: log,
    diagnosticsLog: file,
  );
  // The roots register it through `registerWebworkContentViews`.
  app.registry.register(
    WebworkBodyKind.script.bodyType,
    (context, data) =>
        WebworkScriptSectionBody(key: ValueKey(data.section.id), data: data),
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: handbook()),
    reveal: false,
  );
  return (app: app, host: host, log: log, file: file);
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

TomDiagnosticEvent event(String operation, [TomDiagnosticLevel? level]) =>
    TomDiagnosticEvent(
      operation: operation,
      level: level ?? TomDiagnosticLevel.info,
      fields: const {'documentLocator': locator},
    );

String outputText(WidgetTester tester) =>
    tester.widget<SelectableText>(find.byKey(WebworkOutputPanel.textKey)).data!;

Future<void> pickChannel(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(WebworkOutputPanel.channelSelectKey));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  test('O1: the newest lines within the bound, lines or bytes', () {
    final at = DateTime(2026, 12, 26, 10);
    final lines = [
      for (var i = 0; i < 10; i++) (at.add(Duration(minutes: i)), 'line $i'),
    ];
    final byLines = webworkBoundedOutput(
      lines,
      const WebworkOutputBound(lines: 3, bytes: 1 << 20),
    );
    expect(byLines.lines, ['line 7', 'line 8', 'line 9']);
    expect(byLines.trimmed, isTrue);
    expect(byLines.holdsFrom, at.add(const Duration(minutes: 7)));

    // `line 9\n` is 7 bytes: 15 bytes hold two lines.
    final byBytes = webworkBoundedOutput(
      lines,
      const WebworkOutputBound(lines: 100, bytes: 15),
    );
    expect(byBytes.lines, ['line 8', 'line 9']);

    final all = webworkBoundedOutput(lines, WebworkOutputBound.standard);
    expect(all.trimmed, isFalse);
    expect(all.lines, hasLength(10));
  });

  test('O2: the session log forwards to its sink and keeps the ring', () async {
    final sink = TomInMemoryDiagnostics();
    final log = WebworkSessionLog(sink: sink);
    addTearDown(log.dispose);
    var told = 0;
    log.addListener(() => told++);
    log
      ..log(event('sync.cycle'))
      ..log(event('ai.unavailable'));
    expect(sink.events, hasLength(2));
    expect(log.ring.events.map((e) => e.operation), [
      'sync.cycle',
      'ai.unavailable',
    ]);
    await pumpEventQueue();
    expect(told, 1, reason: 'one notification per burst');
  });

  test('O4: the device key outputBounds, per channel', () {
    final device = TomDeviceSettings(
      locator: 'mem:/device.webwork.yaml',
      storage: TomMemoryStorage(TomMemoryRemote()),
    );
    device[WebworkDeviceKeys.outputBoundsKey] = {
      'scripts': {'lines': 100},
      'sync': {'lines': -3, 'bytes': 2048},
    };
    expect(
      device.outputBoundFor('scripts'),
      const WebworkOutputBound(lines: 100, bytes: 1 << 20),
    );
    expect(
      device.outputBoundFor('sync'),
      const WebworkOutputBound(lines: 5000, bytes: 2048),
    );
    expect(device.outputBoundFor('webwork'), WebworkOutputBound.standard);
    expect(device.outputBounds.keys, {'scripts', 'sync'});
  });

  testWidgets('O3: the channels, their filters, the bound, copy and the log '
      'file', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    h.log
      ..log(event('sync.cycle'))
      ..log(event('ai.unavailable', TomDiagnosticLevel.warn))
      ..log(event('document.open', TomDiagnosticLevel.debug));
    h.app.areaLayout.toggleBottomTab(webworkOutputTabId);
    await tester.pumpAndSettle();

    // Webwork: every event, in its fields.
    expect(outputText(tester), contains('INFO sync.cycle'));
    expect(outputText(tester), contains('WARN ai.unavailable'));
    expect(outputText(tester), contains('documentLocator=$locator'));
    expect(find.byKey(WebworkOutputPanel.holdsFromKey), findsOneWidget);

    // Level: warnings and errors.
    await tester.tap(find.byKey(WebworkOutputPanel.levelSelectKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warnings and errors').last);
    await tester.pumpAndSettle();
    expect(outputText(tester), isNot(contains('sync.cycle')));
    expect(outputText(tester), contains('ai.unavailable'));

    // Operation.
    await tester.tap(find.byKey(WebworkOutputPanel.levelSelectKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(WebworkOutputPanel.operationFieldKey),
      'open',
    );
    await tester.pumpAndSettle();
    expect(outputText(tester).trim().split('\n'), hasLength(1));
    expect(outputText(tester), contains('document.open'));

    // Open log file.
    await tester.tap(find.byKey(WebworkOutputPanel.openLogKey));
    await tester.pump();
    expect(h.file.reveals, 1);

    // Sync: only sync's operations (the operation filter cleared again).
    await tester.enterText(
      find.byKey(WebworkOutputPanel.operationFieldKey),
      '',
    );
    await tester.pumpAndSettle();
    await pickChannel(tester, 'Sync');
    expect(outputText(tester), contains('sync.cycle'));
    expect(outputText(tester), isNot(contains('ai.unavailable')));

    // AI transport.
    await pickChannel(tester, 'AI transport');
    expect(outputText(tester), contains('ai.unavailable'));
    expect(outputText(tester), isNot(contains('sync.cycle')));

    // The bound: the device's for the channel.
    h.app.device.adoptOutputBounds({
      'aiTransport': const WebworkOutputBound(lines: 1, bytes: 1 << 20),
    });
    h.log.log(event('ai.session.failed', TomDiagnosticLevel.error));
    await tester.pumpAndSettle();
    expect(outputText(tester).trim().split('\n'), hasLength(1));
    expect(outputText(tester), contains('ai.session.failed'));
    expect(find.textContaining('older text was dropped'), findsOneWidget);

    // Copy.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.tap(find.byKey(WebworkOutputPanel.copyKey));
    await tester.pump();
    expect(copied, contains('ai.session.failed'));
  });

  testWidgets('S1: script sections, runs (the user\'s and an agent\'s), the '
      'result in full, Cancel', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final scripts = h.app.scripts;
    h.app.areaLayout.toggleBottomTab(webworkScriptsTabId);
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkScriptsPanel.emptyResultKey), findsOneWidget);

    // Run from the tab: the run is listed and shown, with Cancel.
    await tester.tap(
      find.byKey(WebworkScriptsPanel.runButtonKey(locator, idScript)),
    );
    await tester.pump();
    await tester.pump();
    final first = scripts.history.single;
    expect(first.origin, WebworkScriptRunOrigin.user);
    expect(find.byKey(WebworkScriptsPanel.runRowKey(first.id)), findsOneWidget);
    expect(find.byKey(WebworkScriptsPanel.cancelKey(first.id)), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(WebworkScriptsPanel.cancelKey(first.id)),
    );
    await tester.pump();
    await tester.tap(find.byKey(WebworkScriptsPanel.cancelKey(first.id)));
    await tester.pump();
    await tester.pump();
    expect(scripts.isRunning(locator, idScript), isFalse);
    expect(first.result?.record.status, ScriptRunStatus.cancelled);

    // An agent's run through the agent host is listed as an agent's.
    final document = h.app.workspace.documents[locator]!;
    final agentRun = scripts.agentHost.run(
      WebworkScriptRun(
        document: document,
        documentLocator: locator,
        source: WebworkScriptSource(
          source: 'void main() {}',
          sectionId: idScript,
        ),
        profile: ScriptProfile.agent,
      ),
    );
    await tester.pump();
    final second = scripts.history.last;
    expect(second.origin, WebworkScriptRunOrigin.agent);
    expect(find.text('agent'), findsNothing); // not alone
    expect(find.textContaining('agent'), findsWidgets);
    expect(
      find.byKey(WebworkScriptsPanel.cancelKey(second.id)),
      findsNothing,
      reason: "an agent's run is ended by its invocation",
    );
    h.host.finish();
    await tester.runAsync(() => agentRun);
    await tester.pump();

    // The newest run's result is shown in full; selecting the first shows it.
    expect(scripts.selectedRun?.id, second.id);
    expect(
      find.descendant(
        of: find.byKey(WebworkScriptsPanel.resultKey),
        matching: find.textContaining('42'),
      ),
      findsWidgets,
    );
    await tester.ensureVisible(
      find.byKey(WebworkScriptsPanel.runRowKey(first.id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WebworkScriptsPanel.runRowKey(first.id)));
    await tester.pumpAndSettle();
    expect(scripts.selectedRun?.id, first.id);
  });

  testWidgets('S2: the section\'s line of state and Show result', (
    tester,
  ) async {
    final h = harness();
    h.app.tabs.openSection(locator: locator, sectionId: idScript);
    await pumpShell(tester, h.app);
    expect(find.byKey(const Key('webwork-script-source')), findsOneWidget);
    h.app.runScript(const WebworkSectionTarget(locator, idScript));
    await tester.pump();
    await tester.pump();
    // The user's run opens the Scripts tab.
    expect(h.app.areaLayout.bottomTabId, webworkScriptsTabId);
    expect(find.byKey(const Key('webwork-script-state-line')), findsOneWidget);
    expect(find.byKey(const Key('webwork-script-line-cancel')), findsOneWidget);
    h.host.finish();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-script-line-cancel')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('webwork-script-state-text')))
          .data,
      contains('succeeded'),
    );

    // Show result opens the tab on this run, after another was selected.
    h.app.areaLayout.toggleBottomTab(webworkScriptsTabId);
    expect(h.app.areaLayout.isBottomShown, isFalse);
    h.app.scripts.selectRun(-1);
    await tester.tap(find.byKey(const Key('webwork-script-show-result')));
    await tester.pumpAndSettle();
    expect(h.app.areaLayout.isBottomShown, isTrue);
    expect(h.app.areaLayout.bottomTabId, webworkScriptsTabId);
    expect(h.app.scripts.selectedRun?.sectionId, idScript);
  });

  testWidgets('S3: the commands, and the elements\' grades', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.actions.runScriptSectionAction': TomAuthState.none,
        'tom_webwork_ui.output.copyButton': TomAuthState.disabled,
      },
      () async {
        final h = harness();
        await pumpShell(tester, h.app);
        final actions = webworkFrameActions(h.app);
        final context = tester.element(find.byType(WebworkShell));
        actions
            .singleWhere((a) => a.id == 'webwork.toggleScripts')
            .run(context, h.app);
        await tester.pumpAndSettle();
        expect(h.app.areaLayout.bottomTabId, webworkScriptsTabId);
        expect(
          find.byKey(WebworkScriptsPanel.runButtonKey(locator, idScript)),
          findsNothing,
        );
        actions
            .singleWhere((a) => a.id == 'webwork.toggleOutput')
            .run(context, h.app);
        await tester.pumpAndSettle();
        expect(h.app.areaLayout.bottomTabId, webworkOutputTabId);
        h.log.log(event('sync.cycle'));
        await tester.pumpAndSettle();
        final copy = tester.widget<TextButton>(
          find.byKey(WebworkOutputPanel.copyKey),
        );
        expect(copy.onPressed, isNull);
      },
    );
  });
}
