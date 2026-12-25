// UI authorization of actions in the panel shell (the workspace guideline
// ui_authorization.md section 3, Forge's page beside it): a module's
// actions graded under the scope the module was mounted with, in the Tools
// menu and the shortcut menu, and refused when they are run — with the
// tooltip in the shell's own wording and a refresh that shows a new grade.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// A module with four Tools actions, worded and graded by ids of its
/// package.
class _Module extends ForgeKitModule {
  _Module(this.ran);

  final List<String> ran;

  ForgeAction _action(String name) => ForgeAction(
    id: 'tools.$name',
    title: ForgeText.id('actions.${name}Action.label'),
    menu: ForgeMenuLocation.tools,
    execute: (_) async {
      ran.add(name);
      return null;
    },
    isEnabled: () => true,
    isVisible: () => true,
  );

  @override
  String get displayName => 'Tools';
  @override
  void activate(ForgeKitApi api) {}
  @override
  void deactivate() {}
  @override
  List<ForgeEditor> get editors => const [];
  @override
  List<ForgeView> get views => const [];
  @override
  List<ForgeAction> get actions => [
    for (final name in ['save', 'delete', 'export', 'print']) _action(name),
  ];
  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
}

/// Grades a test changes while the shell is shown.
class _Grades extends GradesAuthorizationAdapter {
  _Grades(this.now) : super(const {});

  Map<String, TomAuthState> now;

  @override
  TomAuthState resolveAuth(String resourceKeyPath) =>
      now[resourceKeyPath] ?? TomAuthState.full;
}

const _viewer = {
  'tools.actions.deleteAction': TomAuthState.none,
  'tools.actions.exportAction': TomAuthState.disabled,
  'tools.actions.printAction': TomAuthState.read,
};

void main() {
  late PackageTexts shellTexts;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The shell's module is constructed under its package's name, the
    // module under `tools`; the shell's texts are its own resource file.
    shellTexts = PackageTexts.load('tom_forge_shell');
    installTexts(
      mergeTexts([
        shellTexts.mountedAt(),
        {
          'tools': {
            'actions': {
              for (final name in ['save', 'delete', 'export', 'print'])
                '${name}Action': {'label': 'Do $name'},
            },
          },
        },
      ]),
    );
  });
  tearDown(() {
    clearTexts();
    TomAuthorization.reset();
    kForgeActionAuthDebug = false;
    forgeActionAuthTrailSink = (line) => debugPrint(line);
  });

  testWidgets('the Tools menu, the shortcut menu and executeAction follow '
      'the grades of a module\'s actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ran = <String>[];
    final trail = <String>[];
    final grades = _Grades(_viewer);
    TomAuthorization.adapter = grades;
    kForgeActionAuthDebug = true;
    forgeActionAuthTrailSink = trail.add;

    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'Graded actions',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
    );
    shell.registerModule(
      runInScopePath('tom_forge_shell', TomForgeShellModule.new),
    );
    shell.registerModule(runInScopePath('tools', () => _Module(ran)));
    shell.shortcuts.registerMenu(
      ForgeShortcutMenu(
        triggerKey: LogicalKeyboardKey.keyT,
        label: 'Tools',
        entries: [
          for (final (key, name) in [
            (LogicalKeyboardKey.keyS, 'save'),
            (LogicalKeyboardKey.keyD, 'delete'),
            (LogicalKeyboardKey.keyE, 'export'),
          ])
            ForgeShortcutMenuEntry(
              key: key,
              action: shell.actionRegistry.getAction('tools.$name')!,
            ),
        ],
      ),
    );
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

    const notPermitted = 'You are not permitted to do this.';
    expect(forgeNotPermittedTooltip(), notPermitted);

    Future<void> openTools() async {
      await tester.tap(find.text('Tools').first);
      await tester.pumpAndSettle();
    }

    Future<void> closeMenu() async {
      await tester.tapAt(const Offset(800, 1000));
      await tester.pumpAndSettle();
    }

    // The menu: none is not listed, disabled and read are listed under the
    // tooltip and do nothing, full runs.
    await openTools();
    expect(find.text('Do save'), findsOneWidget);
    expect(find.text('Do delete'), findsNothing);
    for (final label in ['Do export', 'Do print']) {
      expect(
        tester
            .widget<Tooltip>(
              find
                  .ancestor(
                    of: find.text(label),
                    matching: find.byType(Tooltip),
                  )
                  .first,
            )
            .message,
        notPermitted,
        reason: label,
      );
    }
    await tester.tap(find.text('Do export'));
    await tester.pumpAndSettle();
    expect(ran, isEmpty);
    expect(find.text('Do save'), findsOneWidget, reason: 'the menu stays');
    await tester.tap(find.text('Do save'));
    await tester.pumpAndSettle();
    expect(ran, ['save']);

    // The shortcut menu: its hints follow the grades, and a key of a hint
    // the user may not run does nothing.
    expect(shell.shortcuts.openMenu(LogicalKeyboardKey.keyT), isTrue);
    await tester.pumpAndSettle();
    final popup = find.byType(ForgeShortcutMenuPopup);
    Finder inPopup(String label) =>
        find.descendant(of: popup, matching: find.text(label));
    expect(inPopup('Do save'), findsOneWidget);
    expect(inPopup('Do delete'), findsNothing);
    expect(
      tester
          .widget<Tooltip>(
            find
                .ancestor(
                  of: inPopup('Do export'),
                  matching: find.byType(Tooltip),
                )
                .first,
          )
          .message,
      notPermitted,
    );
    shell.shortcuts.handleMenuKey(LogicalKeyboardKey.keyE);
    await tester.pumpAndSettle();
    expect(ran, ['save'], reason: 'the shortcut of a disabled action');
    expect(shell.shortcuts.openMenu(LogicalKeyboardKey.keyT), isTrue);
    await tester.pumpAndSettle();
    shell.shortcuts.handleMenuKey(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    expect(ran, ['save', 'save']);

    // Dispatch: refused whoever asks, written to the trail, nothing shown.
    trail.clear();
    expect(shell.executeAction('tools.delete'), isFalse);
    expect(shell.executeAction('tools.export'), isFalse);
    expect(shell.executeAction('tools.print'), isFalse);
    expect(shell.isActionEnabled('tools.export'), isFalse);
    expect(shell.isActionEnabled('tools.save'), isTrue);
    expect(ran, ['save', 'save']);
    expect(trail, [
      '[FA] refused tools.delete at executeAction: actions.deleteAction is '
          'none',
      '[FA] refused tools.export at executeAction: actions.exportAction is '
          'disabled',
      '[FA] refused tools.print at executeAction: actions.printAction is read',
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    // A refresh shows new grades on the next build.
    grades.now = const {'tools.actions.saveAction': TomAuthState.none};
    TomAuthorization.refresh();
    await tester.pumpAndSettle();
    await openTools();
    expect(find.text('Do save'), findsNothing);
    expect(find.text('Do delete'), findsOneWidget);
    await tester.tap(find.text('Do export'));
    await tester.pumpAndSettle();
    expect(ran, ['save', 'save', 'export']);
    await closeMenu();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 600));
  });
}
