/// webwork 06_woneb1 — Webwork's frame on the area layout: its areas, tabs
/// and frame actions in its words and by their grades (D4 §2.1, §2.9; D12
/// §3.3), and the layout kept by the root's store across a restart.
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeMemoryStateStore;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

WebworkAppState _state() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
  );
}

Future<WebworkAppState> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = _state();
  addTearDown(state.dispose);
  await state.areaLayout.restore();
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(body: WebworkShell(guardsExit: false)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('WONEB1-F1: the Documents area and its tabs in their words; '
      'Configuration opens the settings page beside what is open', (
    tester,
  ) async {
    final state = await _pump(tester);
    final documents = find.byKey(
      TomAreaLayout.areaEntryKey(WebworkAreaIds.documents),
    );
    expect(tester.widget<IconButton>(documents).tooltip, 'Documents');
    expect(
      tester
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(
                TomAreaLayout.leftTabKey(WebworkAreaIds.categoriesTab),
              ),
              matching: find.byType(IconButton),
            ),
          )
          .tooltip,
      'Categories',
    );
    // No Workspace browser registered: no Workspace tab.
    expect(
      find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.workspaceTab)),
      findsNothing,
    );

    await tester.tap(
      find.byKey(TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.configuration)),
    );
    await tester.pumpAndSettle();
    expect(state.areaLayout.pinnedShown, TomPinnedAreaKind.configuration);
    // The left panel only: no settings page opens in the middle (D4 §2.1).
    expect(find.byKey(WebworkConfigurationPanel.panelKey), findsOneWidget);
    expect(state.tabs.activeItem, isNull);
  });

  testWidgets('WONEB1-F2: an area tab graded none is not built; the '
      'Documents area graded none has no entry', (tester) async {
    await withAuthGrades(
      {'tom_webwork_ui.areas.documents.collaborationTab': TomAuthState.none},
      () async {
        await _pump(tester);
        expect(
          find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.collaborationTab)),
          findsNothing,
        );
        expect(
          find.byKey(TomAreaLayout.leftTabKey(WebworkAreaIds.explorerTab)),
          findsOneWidget,
        );
      },
    );
    await withAuthGrades(
      {'tom_webwork_ui.areas.documentsView': TomAuthState.none},
      () async {
        await _pump(tester);
        expect(
          find.byKey(TomAreaLayout.areaEntryKey(WebworkAreaIds.documents)),
          findsNothing,
        );
      },
    );
  });

  testWidgets('WONEB1-F3: a frame action runs by its key', (tester) async {
    final state = await _pump(tester);
    expect(state.areaLayout.isLeftShown, isTrue);
    // Primary+Alt+B: the side panel.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(state.areaLayout.isLeftShown, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('WONEB1-F3b: a frame action graded disabled or none does not '
      'run, by key or from the table', (tester) async {
    await withAuthGrades(
      {
        'tom_area_layout.actions.toggleLeftPanelAction': TomAuthState.disabled,
        'tom_webwork_ui.actions.showConfigurationAction': TomAuthState.none,
      },
      () async {
        final state = await _pump(tester);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await tester.pumpAndSettle();
        expect(state.areaLayout.isLeftShown, isTrue);

        final context = tester.element(find.byType(TomAreaLayout));
        final actions = {for (final a in webworkFrameActions(state)) a.id: a};
        expect(
          actions['webwork.toggleLeftPanel']!.invoke(context, state),
          isFalse,
        );
        expect(state.areaLayout.isLeftShown, isTrue);
        expect(
          actions['webwork.area.configuration']!.invoke(context, state),
          isFalse,
        );
        expect(state.areaLayout.pinnedShown, isNull);
        expect(actions['webwork.nextArea']!.invoke(context, state), isTrue);
      },
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  test('WONEB1-F4: the frame actions of D12 §3.3 this todo offers, with '
      'their ids', () {
    final state = _state();
    addTearDown(state.dispose);
    expect(
      [for (final a in webworkFrameActions(state)) a.id],
      [
        'webwork.toggleLeftPanel',
        'webwork.toggleRightPanel',
        'webwork.toggleBottomPanel',
        'webwork.toggleProblems',
        // Scripts' command joins only where a script host is bound.
        'webwork.toggleOutput',
        'webwork.maximizeMiddle',
        'webwork.maximizeAll',
        'webwork.focusNextRegion',
        'webwork.focusPreviousRegion',
        'webwork.area.documents',
        'webwork.area.configuration',
        'webwork.area.account',
        'webwork.switchArea',
        'webwork.nextArea',
        'webwork.previousArea',
        'webwork.startFresh',
        'webwork.commandSearch',
      ],
    );
  });

  test('WONEB1-F5: the layout comes back from the root\'s store', () async {
    final store = ForgeMemoryStateStore();
    final first = _state();
    addTearDown(first.dispose);
    await first.areaLayout.restore(store: store);
    first.areaLayout
      ..leftWidth = 360
      ..selectLeftTab(WebworkAreaIds.searchTab)
      ..moveArea(WebworkAreaIds.documents, 0);
    await first.areaLayout.flushed();

    final second = _state();
    addTearDown(second.dispose);
    await second.areaLayout.restore(store: store);
    expect(second.areaLayout.leftWidth, 360);
    expect(second.areaLayout.leftTabId, WebworkAreaIds.searchTab);
  });
}
