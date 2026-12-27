/// 06_woneb17: the settings groups with typed values are edited by
/// `tom_configuration_ui`'s editors (D4 §5).
///
/// - T1: sync, AI, scripting, agents, AI trail, log, cache and layout are
///   typed settings; only the location lists, the keys, the tokens, the
///   collaboration backends and the area documents (a choice per area with
///   first use and Choose another) remain panels;
/// - T2: a group's document holds only what differs from the defaults, so a
///   value left alone has nothing to reset;
/// - T3: the state lines of the groups adapted in `webwork_configuration.dart`
///   appear only with something to report: "Applied, but not saved" after a
///   write that did not land, the device theme's override badge, the formula
///   backend of this session and of the next start;
/// - T4: the layout reset is an action whose result says what it did;
/// - T5: every tile is drawn in the Configuration area.
///
/// The helpers here are shared by the tests that were rewritten from the
/// groups' old panels to their tiles.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneprp12_sync_widgets_test.dart' as w12;

/// The description [id].
ForgeConfigurationDescription descriptionOf(String id) =>
    webworkConfigurationDescriptions.singleWhere((d) => d.id == id);

/// The setting [settingId] of description [descriptionId].
ForgeSetting<Object> settingOf(String descriptionId, String settingId) =>
    descriptionOf(descriptionId).settings
        .singleWhere((setting) => setting.id == settingId);

/// The tile of description [id] (its one section).
Finder tileOf(String id) => find.byKey(
  ValueKey(
    'forge.configuration.tile.$id/${descriptionOf(id).sections.single.id}',
  ),
);

/// Pumps the tile of description [id] over [state]'s values, loaded.
Future<void> pumpTile(
  WidgetTester tester,
  WebworkAppState state,
  String id,
) async {
  final configuration = state.configuration;
  final description = descriptionOf(id);
  await tester.pumpWidget(
    w12.hostWidget(
      state,
      Builder(
        builder: (context) {
          configuration.groups.panelContext = context;
          return ForgeConfigurationScope(
            values: configuration.values,
            registry: webworkConfigurationEditors(),
            style: ForgeConfigurationTileStyle.compact,
            iconResolver: webworkConfigurationIcon,
            child: SingleChildScrollView(
              child: ForgeConfigurationTile.of(
                ForgeConfigurationSectionRef(
                  description,
                  description.sections.single,
                ),
                textScope: webworkConfigurationTextScope(),
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.runAsync(configuration.load);
  await tester.pumpAndSettle();
}

/// Loads [state]'s values without drawing anything.
Future<void> loadValues(WidgetTester tester, WebworkAppState state) async {
  await tester.runAsync(state.configuration.load);
}

/// Sets [settingId] of [descriptionId] to [value] through the values service,
/// as its editor does, and waits for the write; answers the refusal of the
/// value itself, if any.
Future<ForgeText?> setSetting(
  WidgetTester tester,
  WebworkAppState state,
  String descriptionId,
  String settingId,
  Object? value,
) async {
  final values = state.configuration.values;
  final problem = await tester.runAsync(() async {
    final problem = await values.set(
      settingOf(descriptionId, settingId),
      value,
    );
    await values.flushed();
    // Persisting callbacks and binding changes settle in microtasks.
    await Future<void>.delayed(const Duration(milliseconds: 1));
    return problem;
  });
  await tester.pump();
  return problem;
}

/// The value of [settingId] of [descriptionId] in effect.
Object? valueOf(
  WebworkAppState state,
  String descriptionId,
  String settingId,
) => state.configuration.values.valueOf<Object>(
  settingOf(descriptionId, settingId),
);

/// Whether [settingId] of [descriptionId] is shown.
bool isShown(WebworkAppState state, String descriptionId, String settingId) =>
    state.configuration.values.isVisible(settingOf(descriptionId, settingId));

/// Whether [settingId] of [descriptionId] can be changed.
bool isEditable(
  WebworkAppState state,
  String descriptionId,
  String settingId,
) => state.configuration.values.isEnabled(settingOf(descriptionId, settingId));

/// Whether [settingId] of [descriptionId] holds a value of its own.
bool isStored(WebworkAppState state, String descriptionId, String settingId) =>
    state.configuration.values.isStored(settingOf(descriptionId, settingId));

/// The state line of [descriptionId].
Future<ForgeStatusInfo> stateOf(
  WidgetTester tester,
  WebworkAppState state,
  String descriptionId,
) async => (await tester.runAsync(
  () => state.configuration.values.statusOf(
    settingOf(descriptionId, 'state') as ForgeStatusSetting,
  ),
))!;

/// What [status] says: its message and its items, one per line.
String said(ForgeStatusInfo status) {
  final textScope = webworkConfigurationTextScope();
  return [
    if (status.message case final message?) textScope.resolve(message),
    for (final item in status.items) item.text,
  ].join('\n');
}

/// Runs the action [actionId] of [settingId] of [descriptionId].
Future<ForgeActionResult> runAction(
  WidgetTester tester,
  WebworkAppState state,
  String descriptionId,
  String settingId,
  String actionId,
) async {
  final result = await tester.runAsync(
    () => state.configuration.values.runAction(
      settingOf(descriptionId, settingId),
      actionId,
    ),
  );
  await tester.pumpAndSettle();
  return result!;
}

/// What [result] says.
String resultText(ForgeActionResult result) => result.message == null
    ? ''
    : webworkConfigurationTextScope().resolve(result.message!);

void main() {
  test('T1: the typed groups have no panel setting; the panels left are the '
      'groups without an editor', () {
    final panels = {
      for (final description in webworkConfigurationDescriptions)
        if (description.settings.any((s) => s is WebworkPanelSetting))
          description.id,
    };
    expect(panels, {
      WebworkConfigurationIds.locations,
      WebworkConfigurationIds.deviceLocations,
      WebworkConfigurationIds.keys,
      WebworkConfigurationIds.tokens,
      WebworkConfigurationIds.collaboration,
      WebworkConfigurationIds.areaDocuments,
      // 07_woneb11: the kit's external tools, drawn by their own panel.
      WebworkConfigurationIds.externalTools,
    });
    expect(webworkConfigurationPanels.keys.toSet(), panels);
    for (final id in [
      WebworkConfigurationIds.sync,
      WebworkConfigurationIds.ai,
      WebworkConfigurationIds.scripting,
      WebworkConfigurationIds.agentTools,
      WebworkConfigurationIds.aiTrail,
      WebworkConfigurationIds.logs,
      WebworkConfigurationIds.cache,
      WebworkConfigurationIds.layout,
    ]) {
      expect(descriptionOf(id).settings, isNotEmpty, reason: id);
    }
  });

  test('T1: the kinds an agent may be given are the nameable ones', () {
    final setting = settingOf(
      WebworkConfigurationIds.agentTools,
      'allowedTypes',
    ) as ForgeStringListSetting;
    final nameable = [
      for (final type in WebworkAgentDefaultScope.nameableTypes) type.name,
    ];
    expect([for (final c in setting.choices!) c.value], nameable);
    expect(setting.defaultValue, nameable);
  });

  testWidgets('T2: a value left alone is not stored; a change is, and reset '
      'takes it back', (tester) async {
    final state = w12.buildState(persistSettings: (_) async => true);
    addTearDown(state.dispose);
    await loadValues(tester, state);
    const sync = WebworkConfigurationIds.sync;
    expect(isStored(state, sync, 'pollInterval'), isFalse);
    expect(isStored(state, sync, 'enabled'), isFalse);

    await setSetting(tester, state, sync, 'pollInterval', 600);
    expect(state.sync.settings.pollInterval, const Duration(seconds: 600));
    expect(isStored(state, sync, 'pollInterval'), isTrue);

    await tester.runAsync(() async {
      await state.configuration.values.reset(settingOf(sync, 'pollInterval'));
      await state.configuration.values.flushed();
    });
    await tester.pump();
    expect(
      state.sync.settings.pollInterval,
      WebworkSyncSettings.defaults.pollInterval,
    );
    expect(isStored(state, sync, 'pollInterval'), isFalse);
  });

  testWidgets('T3: "Applied, but not saved" after a preferences write that '
      'did not land, and only then', (tester) async {
    final state = w12.buildState();
    addTearDown(state.dispose);
    var landing = true;
    state.preferences.persist = (_) async => landing;
    await loadValues(tester, state);
    const preferences = WebworkConfigurationIds.preferences;
    expect(isShown(state, preferences, 'state'), isFalse);

    await setSetting(tester, state, preferences, 'themeMode', 'dark');
    expect(isShown(state, preferences, 'state'), isFalse);

    landing = false;
    await setSetting(tester, state, preferences, 'themeMode', 'light');
    expect(state.preferences.preferences.themeMode, WebworkThemeMode.light);
    expect(isShown(state, preferences, 'state'), isTrue);
    expect(
      said(await stateOf(tester, state, preferences)),
      contains('Applied, but not saved'),
    );

    landing = true;
    await setSetting(tester, state, preferences, 'themeMode', 'dark');
    expect(isShown(state, preferences, 'state'), isFalse);
  });

  testWidgets('T3: the device theme names the synced one it overrides', (
    tester,
  ) async {
    final state = w12.buildState();
    addTearDown(state.dispose);
    state.device.persistThemeOverride = (_) async => true;
    await loadValues(tester, state);
    const appearance = WebworkConfigurationIds.appearance;
    expect(isShown(state, appearance, 'state'), isFalse);

    await setSetting(tester, state, appearance, 'themeOverride', 'dark');
    expect(isShown(state, appearance, 'state'), isTrue);
    expect(
      said(await stateOf(tester, state, appearance)),
      'This device shows Dark; your synced theme is Follow the system.',
    );

    await setSetting(tester, state, appearance, 'themeOverride', '');
    expect(state.device.themeOverride, isNull);
    expect(isShown(state, appearance, 'state'), isFalse);
  });

  testWidgets('T3: the formula backend of this session and of the next '
      'start, and a choice not saved', (tester) async {
    final choice = _FormulaChoice();
    final state = w12.buildState(formulaBackend: choice);
    addTearDown(state.dispose);
    await loadValues(tester, state);
    const formula = WebworkConfigurationIds.formula;
    expect(
      said(await stateOf(tester, state, formula)),
      'This session evaluates with Native (default).',
    );

    choice.saves = false;
    await setSetting(tester, state, formula, 'backend', 'd4rt');
    final text = said(await stateOf(tester, state, formula));
    expect(text, contains('This session evaluates with Native (default).'));
    expect(
      text,
      contains('The next start evaluates with D4rt interpreter (diagnostic).'),
    );
    expect(text, contains('Not saved'));
  });

  testWidgets('T4: the layout reset says what it did', (tester) async {
    final state = w12.buildState();
    addTearDown(state.dispose);
    await loadValues(tester, state);
    final result = await runAction(
      tester,
      state,
      WebworkConfigurationIds.layout,
      'reset',
      'webwork.layout.reset',
    );
    expect(result.outcome, ForgeActionOutcome.success);
    expect(
      resultText(result),
      state.layoutPersistence.clear == null
          ? 'Reset for this session. This build keeps no layout to clear.'
          : 'Reset. The next start uses the default layout too.',
    );
  });

  testWidgets('T5: the typed tiles are drawn in the Configuration area', (
    tester,
  ) async {
    final state = w12.buildState();
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      w12.hostWidget(state, const WebworkConfigurationPanel()),
    );
    await tester.runAsync(state.configuration.load);
    await tester.pumpAndSettle();
    for (final id in [
      WebworkConfigurationIds.sync,
      WebworkConfigurationIds.agentTools,
      WebworkConfigurationIds.layout,
    ]) {
      final tile = tileOf(id);
      await tester.dragUntilVisible(
        tile,
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      expect(tile, findsOneWidget, reason: id);
    }
  });
}

class _FormulaChoice implements WebworkFormulaBackendChoice {
  @override
  String active = 'native';

  @override
  String selected = 'native';

  bool saves = true;

  @override
  Future<bool> select(String id) async {
    selected = id;
    return saves;
  }
}
