/// 06_woneb2: the frame's maximizing, narrow windows and keys in Webwork's
/// desktop shell (D4 §2.6, §2.8; D12 §3.3).
///
/// What these pin:
///
/// - Primary+Shift+M and Primary+Alt+Shift+M maximize the part holding the
///   focus, pressed again restore; the maximize buttons are on the panes
///   (W1);
/// - F6 and Shift+F6 move the focus region to region (W2);
/// - a narrow window collapses the left panel to its strip, and the
///   Documents entry opens it over the middle panel (W3).
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeActionBar, ForgeStatusBar;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const r0 = '02b00000-0000-4000-9000-0000000000a0';
const r1 = '02b00000-0000-4000-9000-0000000000a1';
const locA = 'mem:/w/a/handbook.webwork';

WebworkDocument handbook() => WebworkDocument.of(
  rootId: r0,
  sections: [
    WebworkSection(
      id: r0,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: r1))],
    ),
    WebworkSection(id: r1, headline: 'Intro', type: WebworkBodyKind.richtext),
  ],
);

Future<WebworkAppState> pumpShell(
  WidgetTester tester, {
  Size size = const Size(1600, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locA, document: handbook()),
  );
  app.tabs.openSection(locator: locA, sectionId: r1);
  await tester.pumpAndSettle();
  return app;
}

Future<void> press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool primary = false,
  bool alt = false,
  bool shift = false,
}) async {
  final held = [
    if (primary) LogicalKeyboardKey.metaLeft,
    if (alt) LogicalKeyboardKey.altLeft,
    if (shift) LogicalKeyboardKey.shiftLeft,
  ];
  for (final k in held) {
    await tester.sendKeyDownEvent(k);
  }
  await tester.sendKeyEvent(key);
  for (final k in held.reversed) {
    await tester.sendKeyUpEvent(k);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('W1: the maximize keys maximize the part holding the focus, '
      'pressed again restore', (tester) async {
    final app = await pumpShell(tester);
    final layout = app.areaLayout;
    expect(
      find.byKey(
        TomAreaLayout.maximizeKey(
          TomAreaMaximizable.middlePanel,
          TomAreaMaximizeMode.coverMiddle,
        ),
      ),
      findsWidgets,
    );
    layout.focusRegion(TomAreaRegion.middle);
    await tester.pump();

    await press(tester, LogicalKeyboardKey.keyM, primary: true, shift: true);
    expect(layout.maximized, TomAreaMaximizable.middlePanel);
    expect(layout.maximizeMode, TomAreaMaximizeMode.coverMiddle);
    expect(find.byKey(TomAreaLayout.maximizedKey), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyM, primary: true, shift: true);
    expect(layout.maximized, isNull);

    layout.focusRegion(TomAreaRegion.middle);
    await tester.pump();
    await press(
      tester,
      LogicalKeyboardKey.keyM,
      primary: true,
      alt: true,
      shift: true,
    );
    expect(layout.maximizeMode, TomAreaMaximizeMode.coverAll);
    expect(
      find.byType(ForgeActionBar),
      findsNothing,
      reason: 'icon bar covered',
    );
    expect(find.byType(ForgeStatusBar), findsOneWidget);
    await press(
      tester,
      LogicalKeyboardKey.keyM,
      primary: true,
      alt: true,
      shift: true,
    );
    expect(layout.maximized, isNull);
    expect(find.byType(ForgeActionBar), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('W2: F6 and Shift+F6 move the focus region to region', (
    tester,
  ) async {
    final app = await pumpShell(tester);
    final layout = app.areaLayout;
    layout.focusRegion(TomAreaRegion.actionBar);
    await tester.pump();
    await press(tester, LogicalKeyboardKey.f6);
    expect(layout.focusedRegion, TomAreaRegion.left);
    await press(tester, LogicalKeyboardKey.f6);
    expect(layout.focusedRegion, TomAreaRegion.middle);
    await press(tester, LogicalKeyboardKey.f6, shift: true);
    expect(layout.focusedRegion, TomAreaRegion.left);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('W3: a narrow window collapses the left panel to its strip; '
      'the Documents entry opens it over the middle panel', (tester) async {
    final app = await pumpShell(tester, size: const Size(760, 1000));
    expect(
      find.byKey(TomAreaLayout.collapsedStripKey(TomAreaPanel.left)),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(TomAreaLayout.areaEntryKey(WebworkAreaIds.documents)),
    );
    await tester.pumpAndSettle();
    expect(app.areaLayout.overlayPanel, TomAreaPanel.left);
    expect(
      find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.left)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
