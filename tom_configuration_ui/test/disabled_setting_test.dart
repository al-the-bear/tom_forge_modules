/// A setting whose `enabledWhen` does not hold is drawn as an inactive
/// control: its label is marked disabled for assistive technology (and so
/// for the contrast check, which exempts inactive controls).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

const _master = ForgeBoolSetting(
  id: 'master',
  storage: ForgeSettingStorage('demo.disabled', path: ['master']),
  label: ForgeText.literal('Master switch'),
);

const _dependent = ForgeBoolSetting(
  id: 'dependent',
  storage: ForgeSettingStorage('demo.disabled', path: ['dependent']),
  label: ForgeText.literal('Dependent switch'),
  enabledWhen: ForgeSettingCondition.isTrue('master'),
);

final _description = ForgeConfigurationDescription(
  id: 'demo.disabled',
  title: const ForgeText.literal('Disabled'),
  sections: [
    ForgeSettingsSection(
      id: 'disabled',
      title: const ForgeText.literal('Disabled'),
      settings: const [_master, _dependent],
    ),
  ],
);

/// Whether the text [label] sits under a `Semantics(enabled: false)`.
bool _markedDisabled(WidgetTester tester, String label) {
  var disabled = false;
  tester.element(find.text(label)).visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is Semantics && widget.properties.enabled == false) {
      disabled = true;
      return false;
    }
    return true;
  });
  return disabled;
}

void main() {
  testWidgets('a disabled setting\'s label is marked disabled; an enabled '
      'one\'s is not, and the mark follows the condition', (tester) async {
    final values = ForgeConfigurationValues(
      ForgeMemoryStateStore(),
      descriptions: [_description],
    );
    addTearDown(values.dispose);
    await tester.runAsync(values.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeConfigurationScope(
            values: values,
            child: SingleChildScrollView(
              child: ForgeConfigurationTile.of(
                ForgeConfigurationSectionRef(
                  _description,
                  _description.sections.single,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_markedDisabled(tester, 'Master switch'), isFalse);
    expect(_markedDisabled(tester, 'Dependent switch'), isTrue);

    await tester.runAsync(() async {
      await values.set(_master, true);
      await values.flushed();
    });
    await tester.pumpAndSettle();
    expect(_markedDisabled(tester, 'Dependent switch'), isFalse);
  });
}
