/// The hosted Forge window of wonecmpc31 — a panel application with the
/// Webwork module and the fixture document open — shared by the ordinary
/// tests and the golden tests.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const wonecmpc31Locator = 'mem:/vault/harbour.webwork.zip';
const wonecmpc31Moved = 'mem:/vault/harbour-copy.webwork.zip';
const wonecmpc31Root = 'c3100000-0000-4000-8000-000000000001';
const wonecmpc31Text = 'c3100000-0000-4000-8000-000000000002';
const wonecmpc31Notes = 'c3100000-0000-4000-8000-000000000003';

/// The fixture document: a container with two text sections.
WebworkDocument wonecmpc31Doc() => WebworkDocument.of(
  rootId: wonecmpc31Root,
  sections: [
    WebworkSection(
      id: wonecmpc31Root,
      headline: 'Harbour',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: wonecmpc31Text)),
        WebworkChild(ref: WebworkRef(sectionId: wonecmpc31Notes)),
      ],
    ),
    WebworkSection(
      id: wonecmpc31Text,
      headline: 'Arrivals',
      type: WebworkBodyKind.richtext,
      content: const {
        'blocks': [
          {
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': 'Ships come in at dawn.'},
              ],
            },
          },
        ],
      },
    ),
    WebworkSection(
      id: wonecmpc31Notes,
      headline: 'Notes',
      type: WebworkBodyKind.richtext,
    ),
  ],
);

/// The Forge shell hosting the module, the fixture document open.
class Wonecmpc31Hosted {
  Wonecmpc31Hosted(this.shell, this.module, this.navigatorKey);

  final DefaultShellApi shell;
  final WebworkForgeModule module;
  final GlobalKey<NavigatorState> navigatorKey;

  WebworkAppState get app => module.app!;

  static Wonecmpc31Hosted create(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'wonecmpc31',
      navigatorKey: navigatorKey,
    );
    final module = WebworkForgeModule(navigatorKey: navigatorKey);
    module.activate(shell);
    (shell.modules as DefaultModuleRegistry).register(module);
    shell.applications.add(
      ForgeApplication(
        id: 'panels',
        title: 'Forge',
        layout: const PanelLayout(middlePanels: [MiddlePanelConfig()]),
      ),
      // The module's Webwork full-screen application was added first; the
      // Forge tabs live in this panel application.
      activate: true,
    );
    module.hostOpened(
      WebworkOpenDocument(
        locator: wonecmpc31Locator,
        document: wonecmpc31Doc(),
      ),
    );
    return Wonecmpc31Hosted(shell, module, navigatorKey);
  }

  Widget widget() => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: webworkLightTheme(),
    navigatorKey: navigatorKey,
    home: ForgeShellScaffold(
      shell: shell,
      layoutController: shell.layout as DefaultLayoutController,
      systemState: shell.systemState as DefaultSystemState,
      statusBarController: shell.statusBar,
      notificationManager: shell.notifications as DefaultNotificationManager,
    ),
  );

  /// Releases the module inside the test body: its sync loop holds a timer,
  /// which the binding checks for before any tear-down runs.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    module.deactivate();
    await tester.pump(const Duration(seconds: 1));
  }
}
