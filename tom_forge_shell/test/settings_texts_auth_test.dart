// The shell's own settings page reads its texts from
// lib/resources/tom_forge_shell_en.json under the shell's scope and grades
// its sections, groups and settings there (the workspace guidelines i18n.md
// section 7 and ui_authorization.md section 3): one none, one disabled and
// one read setting, and a group of grade none.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Finder _graded(String settingId) =>
    find.byKey(ValueKey('forge.configuration.graded.$settingId'));

void main() {
  late ForgeConfigurationValues values;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = ForgePreferencesService(stateStore: ForgeMemoryStateStore());
    await tester.runAsync(prefs.load);
    // Without a shell, the shell's descriptions are read under the scope
    // given: its package's name, where flutter_test_config installs them.
    values = forgeShellConfigurationValues(
      prefs,
      config: DefaultConfigManager(),
      shellTextScope: runInScopePath('tom_forge_shell', ForgeTextScope.new),
    );
    addTearDown(values.dispose);
    await tester.runAsync(values.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeConfigurationScope(
            values: values,
            child: ListView(children: forgeConfigurationTiles(values)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the shell\'s sections, groups and settings show the words of '
      'its resource file', (tester) async {
    await pump(tester);
    for (final text in const [
      'Shell',
      'Appearance',
      'Search',
      'Theme',
      'High contrast',
      'Reduce motion',
      'Terminal',
      'Font & Display',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    expect(find.textContaining('configuration.'), findsNothing);
  });

  testWidgets('none hides a setting, disabled shows it without its value, '
      'read shows the value without editing; a group of grade none is left '
      'out with its settings', (tester) async {
    await withAuthGrades(
      const {
        'tom_forge_shell.configuration.forgeShellPanel.highContrastSwitch':
            TomAuthState.none,
        'tom_forge_shell.configuration.forgeShellPanel.reduceMotionSwitch':
            TomAuthState.disabled,
        'tom_forge_shell.configuration.forgeShellPanel.searchUseGitIgnoreSwitch':
            TomAuthState.read,
        'tom_forge_shell.configuration.forgeShellPanel.shellSection.autoSaveSection':
            TomAuthState.none,
      },
      () async {
        await pump(tester);
        expect(find.text('High contrast'), findsNothing);

        expect(find.text('Reduce motion'), findsOneWidget);
        expect(
          find.descendant(
            of: _graded('reduceMotion'),
            matching: find.byType(Switch),
          ),
          findsNothing,
        );

        final gitIgnore = find.descendant(
          of: _graded('searchUseGitIgnore'),
          matching: find.byType(Switch),
        );
        expect(gitIgnore, findsOneWidget);
        final before = values.valueOf(
          ForgeShellConfiguration.searchUseGitIgnore,
        );
        await tester.tap(gitIgnore, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(
          values.valueOf(ForgeShellConfiguration.searchUseGitIgnore),
          before,
        );

        expect(find.text('Auto Save'), findsNothing);
        expect(find.text('Save on focus loss'), findsNothing);
      },
    );
  });
}
