import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';

/// The settings pages of editor types as an application shows them: each
/// type's configuration description drawn as configuration tiles
/// (`tom_configuration_ui`), its texts read and its elements graded in the
/// scope the type was made in ([forgeEditorTypeTextScopes]), its values kept
/// in the kit's editor preferences ([ForgeEditorSettingBinding]) over an
/// in-memory store.
///
/// An editor adapter's suites use it to check the words and grades of its
/// settings page without taking the configuration tiles themselves.
class ForgeEditorSettingsTestBed {
  ForgeEditorSettingsTestBed._(this.values, this.preferences);

  /// Draws the settings pages of [editorTypes] in a tall test surface.
  static Future<ForgeEditorSettingsTestBed> pump(
    WidgetTester tester,
    Iterable<ForgeKitEditorType> editorTypes,
  ) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = ForgeMemoryStateStore();
    final preferences = ForgeKitPreferences(stateStore: store);
    await tester.runAsync(preferences.load);
    final types = editorTypes.toList();
    final values = ForgeConfigurationValues(
      store,
      descriptions: [for (final type in types) ?type.configuration],
      bindings: [ForgeEditorSettingBinding(preferences)],
      textScopes: forgeEditorTypeTextScopes(types),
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
    return ForgeEditorSettingsTestBed._(values, preferences);
  }

  /// The values the tiles edit.
  final ForgeConfigurationValues values;

  /// The editor preferences the values are kept in.
  final ForgeKitPreferences preferences;

  /// The graded row of the setting [settingId] (present while the user may
  /// see it).
  Finder graded(String settingId) =>
      find.byKey(ValueKey('forge.configuration.graded.$settingId'));

  /// The switch of the on/off setting [settingId], when it is drawn (not for
  /// a setting the user may not see or that is disabled).
  Finder switchOf(String settingId) =>
      find.descendant(of: graded(settingId), matching: find.byType(Switch));
}
