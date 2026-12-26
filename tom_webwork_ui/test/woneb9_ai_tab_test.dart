/// 06_woneb9: the AI tab with today's AI (D4 §2.11, D13 §12.5).
///
/// - A1: a root with no AI transport has no AI tab and no AI command — absent,
///   not disabled;
/// - A2: with trails the AI tab sits beside Problems, Output and Scripts and
///   shows the trail view with its session tabs; its command shows and hides
///   it; a starting run brings it to front (`aiTrailAutoOpen`), and not when
///   auto-open is off;
/// - A3: the tab and its command follow their grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

WebworkAppState harness({TomAiTrailController? trail}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
    aiTrail: trail,
  );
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

void startRun(LlmTrails trails, String session, String run) => trails.record(
  session,
  const LlmRunStarted(purpose: 'agent', providerId: 'hosted'),
  runId: run,
);

void main() {
  testWidgets('A1: no AI transport, no AI tab and no AI command', (
    tester,
  ) async {
    final app = harness();
    await pumpShell(tester, app);
    expect(app.aiTrail.isAvailable, isFalse);
    expect([
      for (final t in app.areaLayout.bottomTabs) t.id,
    ], isNot(contains(webworkAiTabId)));
    expect([
      for (final a in webworkFrameActions(app)) a.id,
    ], isNot(contains('webwork.toggleAi')));
    expect(find.byKey(webworkAiTabBodyKey), findsNothing);
  });

  testWidgets('A2: the tab, its command, and a starting run', (tester) async {
    final trails = LlmTrails();
    final trail = TomAiTrailController(trails: trails);
    final app = harness(trail: trail);
    await pumpShell(tester, app);
    expect(
      [for (final t in app.areaLayout.bottomTabs) t.id],
      ['problems', webworkOutputTabId, webworkAiTabId],
    );

    final context = tester.element(find.byType(WebworkShell));
    final toggle = webworkFrameActions(app)
        .singleWhere((a) => a.id == 'webwork.toggleAi');
    toggle.run(context, app);
    await tester.pumpAndSettle();
    expect(find.byKey(webworkAiTabBodyKey), findsOneWidget);
    expect(find.byType(TomAiTrailView), findsOneWidget);
    expect(trail.isOpen, isTrue);
    toggle.run(context, app);
    await tester.pumpAndSettle();
    expect(app.areaLayout.isBottomShown, isFalse);
    expect(trail.isOpen, isFalse);

    // Another tab in front: a starting run brings the AI tab to front, with
    // the session's own tab.
    app.areaLayout.selectBottomTab(webworkOutputTabId);
    await tester.pumpAndSettle();
    startRun(trails, 'chat', 'r1');
    // A running session spins: no settling.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(app.areaLayout.bottomTabId, webworkAiTabId);
    expect(find.byKey(const Key('tom-ai-trail-tab-chat')), findsOneWidget);

    // Auto-open off: the panel stays as it is.
    await trail.applyAutoOpen(false);
    app.areaLayout.toggleBottomTab(webworkAiTabId);
    await tester.pump();
    startRun(trails, 'default', 'r2');
    // A running session spins: no settling.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(app.areaLayout.isBottomShown, isFalse);
    expect(trail.isOpen, isFalse);
  });

  testWidgets('A3: the tab and its command follow their grades', (
    tester,
  ) async {
    await withAuthGrades(
      {'tom_webwork_ui.bottomPanel.aiTab': TomAuthState.none},
      () async {
        final app = harness(trail: TomAiTrailController(trails: LlmTrails()));
        await pumpShell(tester, app);
        app.areaLayout.selectBottomTab(webworkAiTabId);
        await tester.pumpAndSettle();
        expect(find.byKey(webworkAiTabBodyKey), findsNothing);
      },
    );
    await withAuthGrades(
      {'tom_webwork_ui.actions.toggleAiAction': TomAuthState.none},
      () async {
        final app = harness(trail: TomAiTrailController(trails: LlmTrails()));
        await pumpShell(tester, app);
        final toggle = webworkFrameActions(app)
            .singleWhere((a) => a.id == 'webwork.toggleAi');
        expect(toggle.grade(), TomAuthState.none);
        final context = tester.element(find.byType(WebworkShell));
        expect(toggle.invoke(context, app), isFalse);
        await tester.pumpAndSettle();
        expect(app.areaLayout.isBottomShown, isFalse);
      },
    );
  });
}
