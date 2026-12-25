/// The hosted Forge window of wonecmpc30 — a shell with the Webwork module and
/// a panel application beside it, and the fixture document — shared by the
/// ordinary tests and the golden tests.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const wonecmpc30Locator = 'mem:/vault/garden.webwork.zip';
const wonecmpc30Moved = 'mem:/vault/garden-copy.webwork.zip';
const wonecmpc30Root = 'c3000000-0000-4000-8000-000000000001';
const wonecmpc30Text = 'c3000000-0000-4000-8000-000000000002';

/// The fixture document: a container with one text section.
WebworkDocument wonecmpc30Doc() => WebworkDocument.of(
  rootId: wonecmpc30Root,
  sections: [
    WebworkSection(
      id: wonecmpc30Root,
      headline: 'Garden',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: wonecmpc30Text)),
      ],
    ),
    WebworkSection(
      id: wonecmpc30Text,
      headline: 'Planting plan',
      type: WebworkBodyKind.richtext,
      content: const {
        'blocks': [
          {
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': 'Roses by the south wall.'},
              ],
            },
          },
        ],
      },
    ),
  ],
);

/// The Forge shell hosting the module, with a panel application beside it.
class Wonecmpc30Hosted {
  Wonecmpc30Hosted(this.shell, this.module, this.navigatorKey);

  final DefaultShellApi shell;
  final WebworkForgeModule module;
  final GlobalKey<NavigatorState> navigatorKey;

  WebworkAppState get app => module.app!;

  static Wonecmpc30Hosted create(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'wonecmpc30',
      navigatorKey: navigatorKey,
    );
    final module = WebworkForgeModule(navigatorKey: navigatorKey);
    module.activate(shell);
    (shell.modules as DefaultModuleRegistry).register(module);
    // A panel application beside it, as the tom_forge application is in
    // Webforge: the Forge tabs of the session's documents live there.
    shell.applications.add(
      ForgeApplication(
        id: 'panels',
        title: 'Forge',
        layout: const PanelLayout(middlePanels: [MiddlePanelConfig()]),
      ),
    );
    return Wonecmpc30Hosted(shell, module, navigatorKey);
  }

  Widget widget() => MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: navigatorKey,
    home: ForgeShellScaffold(
      shell: shell,
      layoutController: shell.layout as DefaultLayoutController,
      systemState: shell.systemState as DefaultSystemState,
      statusBarController: shell.statusBar,
      notificationManager: shell.notifications as DefaultNotificationManager,
    ),
  );

  /// The module's open command ends here: the document in the session.
  void open() => app.workspace.openDocument(
    WebworkOpenDocument(locator: wonecmpc30Locator, document: wonecmpc30Doc()),
  );

  /// Releases the module inside the test body: its sync loop holds a timer,
  /// which the binding checks for before any tear-down runs.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    module.deactivate();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The Webwork full-screen application's content.
final Finder wonecmpc30Application = find.byKey(
  const Key('webwork-application'),
);
