/// Forge's side of hosting another application's full-screen application
/// (woneb8, Webforge D37 §2.2).
///
/// A stub application — built the way Webwork's is, its module constructing
/// it in the scope of its package — is hosted in Forge's frame: its status
/// items join Forge's one status bar while it is shown and leave when another
/// application is shown, its own action bar replaces the title bar's action
/// cluster, its view reads under its own scope, and the notifications it
/// hands over reach Forge's notification manager. Forge's own applications
/// are unchanged.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';

void main() {
  group('a hosted full-screen application', () {
    testWidgets('HF-1: its status items show in Forge\'s status bar only while '
        'it is shown, each following its own visibility', (tester) async {
      final h = _Harness.create(drawsOwnActionBar: false);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      // A panel application is shown first: the stub's item is not there.
      expect(find.text('Stub sync'), findsNothing);

      await h.switchTo(tester, h.stub.application);
      expect(find.text('Stub sync'), findsOneWidget);
      // One status row, Forge's.
      expect(find.byType(ForgeStatusBarWidget), findsOneWidget);

      h.stub.syncVisible.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Stub sync'), findsNothing);
      h.stub.syncVisible.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Stub sync'), findsOneWidget);

      await h.switchTo(tester, h.panels);
      expect(find.text('Stub sync'), findsNothing);
    });

    testWidgets('HF-1b: a flexible status item stays flexible in Forge\'s '
        'bar, so a long field shrinks instead of overflowing', (tester) async {
      tester.view.physicalSize = const Size(700, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = _Harness.create(drawsOwnActionBar: false, flexibleLong: true);
      await tester.pumpWidget(h.app());
      await h.switchTo(tester, h.stub.application);

      final long = find.textContaining('A long field');
      expect(long, findsOneWidget);
      expect(
        find.ancestor(of: long, matching: find.byType(Flexible)),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(long).width, lessThan(700));
    });

    testWidgets('HF-2: an application drawing its own action bar replaces '
        "the title bar's action cluster while it is shown", (tester) async {
      final h = _Harness.create(drawsOwnActionBar: true);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();
      expect(find.byType(ForgeKitActionBar), findsOneWidget);

      await h.switchTo(tester, h.stub.application);
      expect(find.byType(ForgeKitActionBar), findsNothing);
      expect(find.byKey(_Stub.actionBarKey), findsOneWidget);
      // The application's bar sits directly under the title bar: no menu
      // bar between them.
      expect(find.byType(ForgeMenuBar), findsNothing);

      await h.switchTo(tester, h.panels);
      expect(find.byType(ForgeKitActionBar), findsOneWidget);
    });

    testWidgets('HF-3: an application that draws none keeps the title bar\'s '
        'action cluster', (tester) async {
      final h = _Harness.create(drawsOwnActionBar: false);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      await h.switchTo(tester, h.stub.application);
      expect(find.byType(ForgeKitActionBar), findsOneWidget);
    });

    testWidgets('HF-4: its view reads under the scope its application was '
        'made in', (tester) async {
      final h = _Harness.create(drawsOwnActionBar: false);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();

      await h.switchTo(tester, h.stub.application);
      expect(find.text('scope ${_Stub.package}'), findsOneWidget);
      final layout = h.stub.application.layout as FullScreenLayout;
      expect(layout.textScope.path, _Stub.package);
    });

    testWidgets('HF-5: the notifications it hands over reach Forge\'s '
        'notification manager', (tester) async {
      final h = _Harness.create(drawsOwnActionBar: false);
      await tester.pumpWidget(h.app());
      await tester.pumpAndSettle();
      await h.switchTo(tester, h.stub.application);

      h.stub.notify('Stub saved the document');
      await tester.pumpAndSettle();
      expect(find.text('Stub saved the document'), findsOneWidget);

      // Drain the toast's auto-dismiss timer.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });

  test('HF-6: a full-screen layout defaults to the title bar\'s action bar '
      'and the scope it is made in', () {
    final layout = FullScreenLayout(view: _StubView());
    expect(layout.drawsOwnActionBar, isFalse);
    expect(layout.textScope.path, isEmpty);
    final scoped = forgeInScope(
      _Stub.package,
      () => FullScreenLayout(view: _StubView()),
    );
    expect(scoped.textScope.path, _Stub.package);
  });
}

/// The stub of an application module: it makes its full-screen application
/// in its package's scope, as an application constructs a module, and hands
/// its notifications to the shell.
class _Stub {
  _Stub._(this._shell, this.application, this.syncVisible);

  static const package = 'woneb8_stub_app';
  static const actionBarKey = ValueKey('woneb8.stub.actionBar');

  final ForgeShellApi _shell;
  final ForgeApplication application;
  final ValueNotifier<bool> syncVisible;

  static _Stub create(
    ForgeShellApi shell, {
    required bool drawsOwnActionBar,
    bool flexibleLong = false,
  }) {
    final syncVisible = ValueNotifier(true);
    final application = forgeInScope(
      package,
      () => ForgeApplication(
        id: 'stub',
        title: 'Stub',
        layout: FullScreenLayout(
          view: _StubView(),
          drawsOwnActionBar: drawsOwnActionBar,
        ),
        contributions: ForgeApplicationContributions(
          statusBarItems: [
            StatusBarItem(
              text: ValueNotifier('Stub sync'),
              visible: syncVisible,
              isActive: (_) => true,
            ),
            if (flexibleLong)
              StatusBarItem(
                text: ValueNotifier('A long field ${'that goes on ' * 20}'),
                flex: 1,
                isActive: (_) => true,
              ),
          ],
        ),
      ),
    );
    return _Stub._(shell, application, syncVisible);
  }

  /// Hands a notification over, as the application's own notices are.
  void notify(String message) {
    _shell.notifications.showInformation(message, actions: const ['Show']);
  }
}

class _Harness {
  _Harness._(this.shell, this.panels, this.stub);

  final DefaultShellApi shell;
  final ForgeApplication panels;
  final _Stub stub;

  static _Harness create({
    required bool drawsOwnActionBar,
    bool flexibleLong = false,
  }) {
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'Hosting test',
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    final panels = ForgeApplication(
      id: 'panels',
      title: 'Panels',
      layout: const PanelLayout(middlePanels: [MiddlePanelConfig()]),
    );
    final stub = _Stub.create(
      shell,
      drawsOwnActionBar: drawsOwnActionBar,
      flexibleLong: flexibleLong,
    );
    shell.applications
      ..add(panels)
      ..add(stub.application, activate: false);
    return _Harness._(shell, panels, stub);
  }

  Widget app() => MaterialApp(
    home: ForgeShellScaffold(
      shell: shell,
      layoutController: shell.layout as DefaultLayoutController,
      systemState: shell.systemState as DefaultSystemState,
      statusBarController: shell.statusBar,
      notificationManager: shell.notifications as DefaultNotificationManager,
    ),
  );

  Future<void> switchTo(WidgetTester tester, ForgeApplication app) async {
    shell.applications.activate(app.id);
    await tester.pumpAndSettle();
  }
}

/// The stub's view: its own action bar on top, then what it reads from the
/// context's scope.
class _StubView extends ForgeView {
  @override
  ValueListenable<String> get title => ValueNotifier('Stub');

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.apps;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => Column(
    children: [
      const SizedBox(key: _Stub.actionBarKey, height: 32),
      Text('scope ${ForgeTextScopeWidget.of(context).path}'),
    ],
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
