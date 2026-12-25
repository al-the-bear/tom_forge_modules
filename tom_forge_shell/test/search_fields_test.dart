// The header's quick-open box is a search box (tom_flutter_ui's
// TomTextField with a tomId ending in SearchField): it shows the hint of its
// element in lib/resources/tom_forge_shell_en.json and no label, under the
// scope the shell's module is constructed in, and it is graded there (the
// workspace guidelines i18n.md section 6 and ui_authorization.md section 3).
// The find bar's two boxes are checked where a text editor opens the bar:
// tom_forge_ui's phase_bc_find_notify_overlay_shortcuts_test.dart.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomTextField;
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(TomAuthorization.reset);

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'Search',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
    );
    shell.registerModule(
      runInScopePath('tom_forge_shell', TomForgeShellModule.new),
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
  }

  Finder quickOpenField() => find.byWidgetPredicate(
    (widget) =>
        widget is TomTextField && widget.tomId == 'header.quickOpenSearchField',
  );

  testWidgets('the quick-open box shows its hint and no label', (tester) async {
    await pumpShell(tester);
    expect(quickOpenField(), findsOneWidget);
    final decoration = tester
        .widget<TextField>(
          find.descendant(
            of: quickOpenField(),
            matching: find.byType(TextField),
          ),
        )
        .decoration;
    expect(decoration?.hintText, 'Search files, actions, and settings');
    expect(decoration?.labelText, isNull);
  });

  testWidgets('the quick-open box of grade none is not built', (tester) async {
    await withAuthGrades(
      const {'tom_forge_shell.header.quickOpenSearchField': TomAuthState.none},
      () async {
        await pumpShell(tester);
        // The wrapper stays in the tree; it builds no field.
        expect(
          find.descendant(
            of: quickOpenField(),
            matching: find.byType(TextField),
          ),
          findsNothing,
        );
        expect(find.text('Search files, actions, and settings'), findsNothing);
      },
    );
  });
}
