/// wonetesta18 — D13 §12.5 / D4 §2.11: the AI trail view in the shell. The
/// view itself — its entries, tabs, filter, Copy, the header and the sessions
/// — is `tom_ai_trail_ui`'s and tested there (`test/trail_view_test.dart`).
///
/// * P1–P5 — the panel in the shell: the bottom panel's AI tab, absent
///   without trails, opened by a starting run (and not when auto-open is off),
///   kept level with the bottom panel (its tab, its command, the chip, the
///   close button), the layout reset, the settings switch, and the phone's
///   bottom sheet from the chip.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

const _root = '00000000-0000-4000-8000-0000000018a1';
const _locator = 'mem:/data/trail.webwork';

void _run(
  LlmTrails trails,
  String session,
  String run, {
  WebworkAiTask task = WebworkAiTask.agent,
  bool end = true,
  String answer = 'The answer has **bold** text.',
}) {
  trails
    ..record(session, LlmRunStarted(purpose: (task).name, providerId: 'hosted'),
        runId: run)
    ..record(session, const LlmUserPrompt(instruction: 'Rename it'),
        runId: run)
    ..record(session, const LlmSystemInit(model: 'claude-test'),
        runId: run)
    ..record(session, const LlmThinkingDelta('First I look.\nThen I act.'),
        runId: run)
    ..record(session, LlmTextDelta(answer), runId: run)
    ..record(
      session,
      LlmToolCall(
        callId: '$run-c1',
        name: 'webwork_get_section',
        arguments: const {'sectionId': 'abc'},
      ),
      runId: run,
    )
    ..record(
      session,
      LlmToolResult(
        callId: '$run-c1',
        isError: false,
        text: 'Chapter 1',
        fullLength: 9,
      ),
      runId: run,
    )
    ..record(
      session,
      LlmToolCall(callId: '$run-c2', name: 'webwork_update_section'),
      runId: run,
    )
    ..record(
      session,
      LlmToolResult(
        callId: '$run-c2',
        isError: true,
        text: 'E_NOT_FOUND',
        fullLength: 11,
      ),
      runId: run,
    )
    ..record(session, const LlmRetry(attempt: 2, cause: 'overloaded'),
        runId: run)
    ..record(session, const LlmUsage(
        inputTokens: 120, outputTokens: 40, costUsd: 0.0021), runId: run);
  if (end) {
    trails.record(
      session,
      LlmRunCompleted(report: _report, toolCalls: 2, duration: Duration(milliseconds: 2300)),
      runId: run,
    );
  }
}

WebworkAppState _state({TomAiTrailController? trail}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
      codecs: const [WebworkBundleDocumentCodec()],
    ),
    keys: keys,
    aiTrail: trail,
  );
}

Future<WebworkAppState> _shell(
  WidgetTester tester, {
  TomAiTrailController? trail,
  Size size = const Size(1200, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final state = _state(trail: trail);
  addTearDown(state.dispose);
  await tester.pumpWidget(MaterialApp(
    home: WebworkAppScope(
      state: state,
      child: const Scaffold(body: WebworkShell()),
    ),
  ));
  state.workspace.openDocument(WebworkOpenDocument(
    locator: _locator,
    document: WebworkDocument.of(rootId: _root, sections: [
      WebworkSection(
        id: _root,
        headline: 'Notes',
        type: WebworkBodyKind.richtext,
        content: {'text': 'Body.'},
      ),
    ]),
  ));
  state.tabs.openSection(locator: _locator, sectionId: _root);
  await tester.pump();
  return state;
}

void main() {
  testWidgets('WONETESTA18-P1: a root without trails has no panel and no chip '
      '[1012]',
      (tester) async {
    await _shell(tester);
    expect(find.byKey(const Key('tom-ai-trail-chip')), findsNothing);
    expect(find.byKey(webworkAiTabBodyKey), findsNothing);
  });

  testWidgets('WONETESTA18-P2: a starting run opens the panel and writes the '
      'state; with auto-open off it stays closed [1012]', (tester) async {
    final trails = LlmTrails();
    final writes = <(bool, double)>[];
    final c = TomAiTrailController(trails: trails)
      ..persistPanel = (open, height) async {
        writes.add((open, height));
        return true;
      };
    final state = await _shell(tester, trail: c);
    expect(find.byKey(const Key('tom-ai-trail-chip')), findsOneWidget);
    expect(find.byKey(webworkAiTabBodyKey), findsNothing);

    _run(trails, 'default', 'r', end: false);
    await tester.pump();
    final panel = find.byKey(webworkAiTabBodyKey);
    expect(panel, findsOneWidget);
    expect(writes, [(true, TomAiTrailController.defaultHeight)]);
    // In the bottom panel, below the editing area.
    final editor = tester.getRect(find.byKey(TomAreaLayout.paneKey(0)));
    final rect = tester.getRect(panel);
    expect(rect.top, greaterThanOrEqualTo(editor.bottom));
    expect(rect.left, editor.left);
    expect(tester.widget<Text>(
        find.byKey(const Key('tom-ai-trail-chip-count'))).data, '1');

    await tester.tap(find.byKey(const Key('tom-ai-trail-close')));
    await tester.pump();
    expect(panel, findsNothing);

    await c.applyAutoOpen(false);
    _run(trails, 'chat', 's');
    await tester.pump();
    expect(panel, findsNothing);
    expect(state.aiTrail.isOpen, isFalse);
  });

  testWidgets('WONETESTA18-P3: the trail panel is the bottom panel\'s AI '
      'tab: a trail found open shows it at the trail\'s height, and hiding '
      'the panel or showing another tab closes the trail [1012]',
      (tester) async {
    final writes = <(bool, double)>[];
    final c = TomAiTrailController(trails: LlmTrails())
      ..adopt(open: true, height: 260)
      ..persistPanel = (open, height) async {
        writes.add((open, height));
        return true;
      };
    final state = await _shell(tester, trail: c);
    final layout = state.areaLayout;
    expect(layout.isBottomShown, isTrue);
    expect(layout.bottomTabId, webworkAiTabId);
    expect(layout.bottomHeight, 260);
    expect(find.byKey(webworkAiTabBodyKey), findsOneWidget);

    // Another tab to front: the trail is closed, written once.
    layout.selectBottomTab(webworkOutputTabId);
    await tester.pump();
    expect(c.isOpen, isFalse);
    expect(find.byKey(webworkAiTabBodyKey), findsNothing);
    expect(writes, [(false, 260.0)]);

    // The AI command shows it again, and hides the panel the second time.
    layout.toggleBottomTab(webworkAiTabId);
    await tester.pump();
    expect(c.isOpen, isTrue);
    layout.toggleBottomTab(webworkAiTabId);
    await tester.pump();
    expect(c.isOpen, isFalse);
    expect(layout.isBottomShown, isFalse);

    // The status-line chip opens the tab, the view's close button hides it.
    await tester.tap(find.byKey(const Key('tom-ai-trail-chip')));
    await tester.pump();
    expect(layout.isBottomShown && layout.bottomTabId == webworkAiTabId,
        isTrue);
    await tester.tap(find.byKey(const Key('tom-ai-trail-close')));
    await tester.pump();
    expect(layout.isBottomShown, isFalse);
    // One write per change of the open state.
    expect([for (final w in writes) w.$1], [false, true, false, true, false]);
  });

  testWidgets('WONETESTA18-P4: the layout reset closes the panel at its '
      'default height; the settings switch writes auto-open [1012]',
      (tester) async {
    final autoOpen = <bool>[];
    final c = TomAiTrailController(trails: LlmTrails())
      ..adopt(open: true, height: 320)
      ..persistAutoOpen = (value) async {
        autoOpen.add(value);
        return true;
      };
    final state = await _shell(tester, trail: c);
    state.areaLayout.showPinned(TomPinnedAreaKind.configuration);
    await tester.pump();
    // The contents in the left panel and the page's own tab: either opens it.
    await tester.tap(find.text('This device').first);
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('webwork-settings-ai-trail-auto-open'));
    await tester.scrollUntilVisible(toggle, 100,
        scrollable: find.descendant(
            of: find.byKey(const Key('webwork-settings-panel')),
            matching: find.byType(Scrollable)).first);
    await tester.tap(toggle);
    await tester.pump();
    expect(autoOpen, [false]);
    expect(c.autoOpen, isFalse);

    final reset = find.byKey(const Key('webwork-settings-layout-reset'));
    await tester.scrollUntilVisible(reset, -100,
        scrollable: find.descendant(
            of: find.byKey(const Key('webwork-settings-panel')),
            matching: find.byType(Scrollable)).first);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(c.isOpen, isFalse);
    expect(c.height, TomAiTrailController.defaultHeight);
  });

  testWidgets('WONETESTA18-P5: on the phone the chip counts running sessions '
      'and opens the trail as a bottom sheet [1012]', (tester) async {
    final trails = LlmTrails();
    final c = TomAiTrailController(trails: trails);
    await _shell(tester, trail: c, size: const Size(360, 800));
    _run(trails, 'default', 'a', end: false);
    _run(trails, 'chat', 'b', end: false);
    await tester.pump();
    expect(find.byKey(webworkAiTabBodyKey), findsNothing);
    expect(tester.widget<Text>(
        find.byKey(const Key('tom-ai-trail-chip-count'))).data, '2');

    await tester.tap(find.byKey(const Key('tom-ai-trail-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('tom-ai-trail-sheet')), findsOneWidget);
    expect(find.byKey(const Key('tom-ai-trail-tab-chat')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-ai-trail-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('tom-ai-trail-sheet')), findsNothing);
  });
}

const _report = LlmCallReport(
  providerId: 'fake',
  modelId: '',
  anchorHash: '',
  promptHash: '',
  tokensIn: 0,
  tokensOut: 0,
  retries: 0,
  wallClockMs: 0,
);
