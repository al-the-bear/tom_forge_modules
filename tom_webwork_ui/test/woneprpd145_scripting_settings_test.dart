/// woneprpd145 — the D3 §1.2 `scripting` ceiling is editable per profile in
/// the scripting tile, only ever withholds, reaches the next run, and a
/// refused write says so.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;
import 'woneprpc108_script_controller_test.dart' show FakeScriptHost;

WebworkAppState _state({
  WebworkScriptHost? host,
  Future<bool> Function(ScriptingPermissionSet)? persist,
  ScriptingPermissionSet settings = ScriptingPermissionSet.empty,
}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
    scripts: WebworkScriptController(
      host: host,
      persistSettings: persist,
      settings: settings,
    ),
  );
}

const _scripting = WebworkConfigurationIds.scripting;

void main() {
  testWidgets('WONEPRPD145-U1: absent when no script host is linked', (
    tester,
  ) async {
    final state = _state();
    addTearDown(state.dispose);
    expect(state.configuration.isAvailable(_scripting), isFalse);
    final linked = _state(host: FakeScriptHost());
    addTearDown(linked.dispose);
    expect(linked.configuration.isAvailable(_scripting), isTrue);
  });

  testWidgets(
    'WONEPRPD145-U2: each profile shows its defaults, and what a profile '
    'lacks cannot be switched on',
    (tester) async {
      final state = _state(host: FakeScriptHost());
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _scripting);

      for (final name in ['dcliBridges', 'agentsApi', 'allowSave']) {
        expect(
          w17.valueOf(state, _scripting, 'full.$name'),
          isTrue,
          reason: 'full has $name by default',
        );
        expect(w17.isEditable(state, _scripting, 'full.$name'), isTrue);
        expect(w17.valueOf(state, _scripting, 'agent.$name'), isFalse);
        expect(
          w17.isEditable(state, _scripting, 'agent.$name'),
          isFalse,
          reason: 'a setting can withhold, never add',
        );
      }
      final help = webworkConfigurationTextScope().resolve(
        w17.settingOf(_scripting, 'agent.agentsApi').help!,
      );
      expect(
        help,
        contains("keeps an agent's script from starting another agent"),
      );
      expect(w17.valueOf(state, _scripting, 'full.timeout'), 30);
      expect(w17.valueOf(state, _scripting, 'agent.timeout'), 10);
      final textScope = webworkConfigurationTextScope();
      expect(
        textScope.resolve(w17.settingOf(_scripting, 'full.timeout').help!),
        contains('at most 30'),
      );
      expect(
        textScope.resolve(w17.settingOf(_scripting, 'agent.timeout').help!),
        contains('at most 10'),
      );
    },
  );

  testWidgets(
    'WONEPRPD145-U3: withholding is applied, persisted, and is what a run '
    'resolves against',
    (tester) async {
      final written = <ScriptingPermissionSet>[];
      final host = FakeScriptHost();
      final state = _state(
        host: host,
        persist: (set) async {
          written.add(set);
          return true;
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _scripting);

      await w17.setSetting(
        tester,
        state,
        _scripting,
        'full.dcliBridges',
        false,
      );
      await w17.setSetting(tester, state, _scripting, 'agent.timeout', 4);

      final expected = ScriptingPermissionSet.empty
          .withProfile(
            ScriptProfile.full,
            const WebworkScriptPermissionsNarrowing(dcliBridges: false),
          )
          .withProfile(
            ScriptProfile.agent,
            const WebworkScriptPermissionsNarrowing(
              timeout: Duration(seconds: 4),
            ),
          );
      expect(written.last, expected);
      expect(state.scripts.settings, expected);
      expect(state.scripts.settingsPersisted, isTrue);
      expect(
        w17.said(await w17.stateOf(tester, state, _scripting)),
        isNot(contains('Applied, but not saved')),
      );

      final resolution = webworkResolveScriptPermissions(
        profile: ScriptProfile.full,
        settings: state.scripts.settings,
      );
      expect(resolution.ceiling.dcliBridges, isFalse);
      expect(resolution.settingsWithheld, ['dcliBridges']);
    },
  );

  testWidgets('WONEPRPD145-U4: a refused write is applied and said', (
    tester,
  ) async {
    final state = _state(host: FakeScriptHost(), persist: (_) async => false);
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _scripting);
    await w17.setSetting(tester, state, _scripting, 'full.allowSave', false);

    expect(
      state.scripts.settings.forProfile(ScriptProfile.full).allowSave,
      isFalse,
      reason: 'the ceiling holds for this session regardless',
    );
    expect(
      w17.said(await w17.stateOf(tester, state, _scripting)),
      contains('Applied, but not saved'),
    );
  });

  testWidgets('WONEPRPD145-U5: a longer run than the default is refused', (
    tester,
  ) async {
    final written = <ScriptingPermissionSet>[];
    final state = _state(
      host: FakeScriptHost(),
      persist: (set) async {
        written.add(set);
        return true;
      },
    );
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _scripting);

    expect(
      await w17.setSetting(tester, state, _scripting, 'full.timeout', 120),
      isNotNull,
      reason: 'a setting can shorten a run, not lengthen it',
    );
    expect(written, isEmpty);
    expect(w17.valueOf(state, _scripting, 'full.timeout'), 30);
  });

  testWidgets('WONEPRPD145-U6: a stored ceiling is shown as it stands', (
    tester,
  ) async {
    final stored = ScriptingPermissionSet.empty.withProfile(
      ScriptProfile.full,
      const WebworkScriptPermissionsNarrowing(
        allowSave: false,
        timeout: Duration(seconds: 7),
      ),
    );
    final state = _state(host: FakeScriptHost(), settings: stored);
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _scripting);

    expect(w17.valueOf(state, _scripting, 'full.allowSave'), isFalse);
    expect(w17.valueOf(state, _scripting, 'full.dcliBridges'), isTrue);
    expect(w17.valueOf(state, _scripting, 'full.timeout'), 7);
    expect(w17.isStored(state, _scripting, 'full.dcliBridges'), isFalse);
  });
}
