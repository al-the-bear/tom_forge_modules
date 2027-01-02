/// 06_woneb15: the status line on the shared status bar (D4 §2.3).
///
/// What these pin:
///
/// - the desktop shell draws the shared status bar with every D4 §2.3 field
///   of the active tab and the sync indicator, in Webwork's colours (S1);
/// - at a text scale of 2 the bar grows, every field's text lies inside it
///   and nothing overflows (S2);
/// - a field graded none is left out, one graded disabled is shown and
///   inert (S3).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const r0 = '15b00000-0000-4000-9000-0000000000a0';
const r1 = '15b00000-0000-4000-9000-0000000000a1';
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
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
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
    MediaQuery(
      data: MediaQueryData(
        size: const Size(1600, 1000),
        textScaler: TextScaler.linear(textScale),
      ),
      child: MaterialApp(
        home: WebworkAppScope(
          state: app,
          child: const Scaffold(body: SafeArea(child: WebworkShell())),
        ),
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

Finder get bar => find.byType(ForgeStatusBar);

Finder field(String key) =>
    find.descendant(of: bar, matching: find.byKey(Key(key)));

const fields = [
  'webwork-status-document',
  'webwork-status-key',
  'webwork-status-section',
  'webwork-status-dirty',
  'webwork-status-view-mode',
];

void main() {
  testWidgets('S1: the shell draws the shared status bar with every field '
      'of the active tab, in Webwork\'s colours', (tester) async {
    await pumpShell(tester);
    expect(bar, findsOneWidget);
    for (final key in fields) {
      expect(field(key), findsOneWidget, reason: key);
    }
    expect(
      find.descendant(of: bar, matching: find.byType(WebworkSyncIndicator)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.text('handbook (dir)')),
      findsOneWidget,
    );
    final context = tester.element(bar);
    final theme = Theme.of(context);
    final container = tester.widget<Container>(
      find.descendant(of: bar, matching: find.byType(Container)).first,
    );
    expect(container.color, theme.colorScheme.surfaceContainerHighest);
    expect(
      theme.extension<ForgeShellTheme>()?.statusBarForeground,
      theme.colorScheme.onSurface,
    );

    await tester.tap(field('webwork-status-document'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-status-document-popover')), findsOne);
  });

  testWidgets('S2: at a text scale of 2 the bar grows and every field lies '
      'inside it', (tester) async {
    await pumpShell(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(bar);
    expect(rect.height, greaterThan(24));
    for (final key in fields) {
      final inside = tester.getRect(field(key));
      expect(inside.top, greaterThanOrEqualTo(rect.top), reason: key);
      expect(inside.bottom, lessThanOrEqualTo(rect.bottom), reason: key);
      expect(inside.right, lessThanOrEqualTo(rect.right), reason: key);
    }
  });

  testWidgets('S3: a field graded none is left out; one graded disabled is '
      'shown and opens nothing', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.status.documentButton': TomAuthState.none,
        'tom_webwork_ui.status.viewModeSelect': TomAuthState.disabled,
      },
      () async {
        await pumpShell(tester);
        expect(field('webwork-status-document'), findsNothing);
        expect(field('webwork-status-section'), findsOneWidget);
        expect(field('webwork-status-view-mode'), findsOneWidget);
        await tester.tap(
          field('webwork-status-view-mode'),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('webwork-status-view-mode-source')),
          findsNothing,
        );
      },
    );
  });
}
