/// A setting shown or enabled by a fact the application answers
/// (`ForgeSettingCondition.hook`): the tile asks the condition provider and
/// shows, hides, enables and disables the setting again when the provider's
/// `changes` fire.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

const _budget = ForgeBoolSetting(
  id: 'budget',
  storage: ForgeSettingStorage('demo.hooked', path: ['budget']),
  label: ForgeText.literal('Agent budget'),
  visibleWhen: ForgeSettingCondition.hook('demo.hasScriptHost'),
);

const _trail = ForgeBoolSetting(
  id: 'trail',
  storage: ForgeSettingStorage('demo.hooked', path: ['trail']),
  label: ForgeText.literal('Move the trail'),
  enabledWhen: ForgeSettingCondition.hook('demo.rootCanMove'),
);

final _description = ForgeConfigurationDescription(
  id: 'demo.hooked',
  title: const ForgeText.literal('Hooked'),
  sections: [
    ForgeSettingsSection(
      id: 'hooked',
      title: const ForgeText.literal('Hooked'),
      settings: const [_budget, _trail],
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
  testWidgets('the tile shows and enables a setting by what the application '
      'answers, and follows its changes', (tester) async {
    var hasScriptHost = false;
    var rootCanMove = false;
    final changed = StreamController<void>.broadcast();
    addTearDown(changed.close);
    final values = ForgeConfigurationValues(
      ForgeMemoryStateStore(),
      descriptions: [_description],
      hooks: ForgeSettingHooks(
        conditions: [
          ForgeCallbackConditionProvider(
            id: 'demo.hasScriptHost',
            onHolds: (_) => hasScriptHost,
            changes: changed.stream,
          ),
          ForgeCallbackConditionProvider(
            id: 'demo.rootCanMove',
            onHolds: (_) => rootCanMove,
            changes: changed.stream,
          ),
        ],
      ),
    );
    addTearDown(values.dispose);
    expect(_description.problems(hooks: values.hooks), isEmpty);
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

    expect(find.text('Agent budget'), findsNothing);
    expect(find.text('Move the trail'), findsOneWidget);
    expect(_markedDisabled(tester, 'Move the trail'), isTrue);

    hasScriptHost = true;
    rootCanMove = true;
    await tester.runAsync(() async {
      changed.add(null);
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(find.text('Agent budget'), findsOneWidget);
    expect(_markedDisabled(tester, 'Move the trail'), isFalse);

    hasScriptHost = false;
    await tester.runAsync(() async {
      changed.add(null);
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(find.text('Agent budget'), findsNothing);
  });
}
