// The shell's chrome reads its texts from lib/resources/tom_forge_shell_en.json
// under the scope the shell's module is constructed in, and its elements are
// graded there (the workspace guidelines i18n.md section 7 and
// ui_authorization.md section 3): the menu bar, the header's buttons and
// the menu entries, with a none, a disabled and a read element, and the
// whole chrome mounted under a nested scope.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(TomAuthorization.reset);

  /// The shell with its module constructed in [scopePath], in a scaffold.
  Future<DefaultShellApi> pumpShell(
    WidgetTester tester, {
    String scopePath = 'tom_forge_shell',
  }) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'Chrome',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
    );
    shell.registerModule(runInScopePath(scopePath, TomForgeShellModule.new));
    await tester.pumpWidget(
      MaterialApp(
        home: ForgeShellScaffold(
          shell: shell,
          layoutController: shell.layout as DefaultLayoutController,
          systemState: shell.systemState as DefaultSystemState,
          statusBarController: shell.statusBar,
          notificationManager:
              shell.notifications as DefaultNotificationManager,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return shell;
  }

  Future<void> openFileMenu(WidgetTester tester) async {
    await tester.tap(find.text('File').first);
    await tester.pumpAndSettle();
  }

  testWidgets('mounted under a nested scope the chrome reads its texts '
      'there', (tester) async {
    installTexts(
      PackageTexts.load('tom_forge_shell').mountedAt('workbench.shell'),
    );
    await pumpShell(tester, scopePath: 'workbench.shell');
    expect(find.text('File'), findsOneWidget);
    expect(find.byTooltip('Reset Panel Sizes'), findsOneWidget);
    expect(find.textContaining('menu.'), findsNothing);
    await openFileMenu(tester);
    expect(find.text('Save All'), findsOneWidget);
    expect(find.textContaining('workbench.shell'), findsNothing);
  });

  testWidgets('a header button of grade none is not built', (tester) async {
    await withAuthGrades(
      const {
        'tom_forge_shell.header.resetPanelSizesIconButton': TomAuthState.none,
      },
      () async {
        await pumpShell(tester);
        expect(find.byTooltip('Reset Panel Sizes'), findsNothing);
        expect(find.byTooltip('Reset Panel Locations'), findsOneWidget);
      },
    );
  });

  testWidgets('a header button of grade disabled takes no tap', (tester) async {
    await withAuthGrades(
      const {
        'tom_forge_shell.header.resetPanelLocationsIconButton':
            TomAuthState.disabled,
      },
      () async {
        await pumpShell(tester);
        final button = find.byTooltip('Reset Panel Locations');
        expect(button, findsOneWidget);
        expect(
          tester
              .widgetList<AbsorbPointer>(
                find.ancestor(of: button, matching: find.byType(AbsorbPointer)),
              )
              .any((pointer) => pointer.absorbing),
          isTrue,
        );
      },
    );
  });

  testWidgets('menu entries: none is not listed, read is listed inactive '
      'under the not-permitted tooltip', (tester) async {
    await withAuthGrades(
      const {
        'tom_forge_shell.menu.file.saveAllMenuItem': TomAuthState.none,
        'tom_forge_shell.menu.file.saveMenuItem': TomAuthState.read,
      },
      () async {
        await pumpShell(tester);
        await openFileMenu(tester);
        expect(find.text('Save All'), findsNothing);
        expect(find.text('Save'), findsOneWidget);
        expect(
          tester
              .widget<Tooltip>(
                find
                    .ancestor(
                      of: find.text('Save'),
                      matching: find.byType(Tooltip),
                    )
                    .first,
              )
              .message,
          'You are not permitted to do this.',
        );
        expect(find.text('New File'), findsOneWidget);
      },
    );
  });
}
