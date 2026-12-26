/// woneprpc84 — the AI tile offers what is answering, never a free-text
/// box.
///
/// The value at stake is `hostedWorkspace`, and it is not guessable: a VS Code
/// window reports the basename of its open `.code-workspace` file without the
/// extension, falling back to the workspace's reported name and then to the
/// root folder's basename. This workspace's folder is `tom_agent_container`
/// and it answers `webwork`. A user typing what they can see would miss, and
/// the miss reports as `unreachable` — which reads as "the editor is not
/// running" and sends them looking in the wrong place.
///
/// So the tile's contract is: list what is answering, keep "whichever
/// answers" as the default, and **never silently drop a pin that is not
/// currently answering** — settings are routinely edited with the editor
/// closed, and erasing a correct configuration for being momentarily
/// unverifiable is worse than the problem it tidies.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;

WebworkAppState _state({
  Future<List<WebworkAiWorkspaceCandidate>> Function()? discover,
  Future<bool> Function(WebworkAiSettings)? persist,
  WebworkAiSettings settings = WebworkAiSettings.defaults,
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
    ai: WebworkAiController(
      discoverWorkspaces: discover,
      persistSettings: persist,
      settings: settings,
    ),
  );
}

const _webwork = WebworkAiWorkspaceCandidate(identity: 'webwork', port: 19900);
const _other = WebworkAiWorkspaceCandidate(identity: 'other', port: 19901);
const _aiGroup = WebworkConfigurationIds.ai;

/// The windows offered, as `value: label`.
Future<List<String>> _offered(
  WidgetTester tester,
  WebworkAppState state,
) async {
  final choices = await tester.runAsync(
    () => state.configuration.values.choicesFor(
      w17.settingOf(_aiGroup, 'hostedWorkspace'),
    ),
  );
  final textScope = webworkConfigurationTextScope();
  return [
    for (final ForgeSettingChoice(:value, :label) in choices!)
      '$value: ${textScope.resolve(label)}',
  ];
}

/// Pumps the AI tile and looks for the windows, as its action does.
Future<void> _show(WidgetTester tester, WebworkAppState state) async {
  await w17.pumpTile(tester, state, _aiGroup);
  await w17.runAction(
    tester,
    state,
    _aiGroup,
    'hostedWorkspace',
    'webwork.ai.rescan',
  );
}

void main() {
  group('woneprpc84 the ai tile', () {
    testWidgets('C84-9: windows are looked for on request, and the state '
        'line says none was yet', (tester) async {
      var scans = 0;
      final state = _state(
        discover: () async {
          scans++;
          return [_webwork];
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      expect(scans, 0, reason: 'a scan probes local ports: the user starts it');
      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        contains('No VS Code window looked for yet'),
      );
      expect(await _offered(tester, state), isEmpty);

      await w17.runAction(
        tester,
        state,
        _aiGroup,
        'hostedWorkspace',
        'webwork.ai.rescan',
      );
      expect(scans, 1);
      expect(await _offered(tester, state), [
        'webwork: webwork — answering on port 19900',
      ]);
    });

    testWidgets('C84-10: the tile offers the identities that answered', (
      tester,
    ) async {
      final state = _state(discover: () async => [_webwork, _other]);
      addTearDown(state.dispose);
      await _show(tester, state);

      expect(
        await _offered(tester, state),
        [
          'other: other — answering on port 19901',
          'webwork: webwork — answering on port 19900',
        ],
        reason:
            'THE POINT: the value the user could not have guessed is '
            'offered rather than asked for; the port tells two windows apart',
      );
      final setting =
          w17.settingOf(_aiGroup, 'hostedWorkspace') as ForgeChoiceSetting;
      expect(setting.allowNone, isTrue);
      expect(
        webworkConfigurationTextScope().resolve(setting.noneLabel!),
        'Whichever window answers',
      );
      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        contains('2 VS Code windows answer.'),
      );
    });

    testWidgets('C84-11: choosing one round-trips through the settings', (
      tester,
    ) async {
      final written = <WebworkAiSettings>[];
      final state = _state(
        discover: () async => [_webwork, _other],
        persist: (settings) async {
          written.add(settings);
          return true;
        },
      );
      addTearDown(state.dispose);
      await _show(tester, state);

      await w17.setSetting(
        tester,
        state,
        _aiGroup,
        'hostedWorkspace',
        'webwork',
      );

      expect(state.ai.settings.hostedWorkspace, 'webwork');
      expect(written.single.hostedWorkspace, 'webwork');
      expect(
        WebworkAiSettings.decode(written.single.encode()).hostedWorkspace,
        'webwork',
        reason: 'the value has to survive the fragment, not just the object',
      );
      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        isNot(contains('Applied, but not saved')),
      );
    });

    testWidgets('C84-12: "whichever answers" unpins, and is the default', (
      tester,
    ) async {
      final written = <WebworkAiSettings>[];
      final state = _state(
        discover: () async => [_webwork],
        persist: (settings) async {
          written.add(settings);
          return true;
        },
        settings: const WebworkAiSettings(hostedWorkspace: 'webwork'),
      );
      addTearDown(state.dispose);
      await _show(tester, state);
      expect(w17.isStored(state, _aiGroup, 'hostedWorkspace'), isTrue);

      await w17.setSetting(tester, state, _aiGroup, 'hostedWorkspace', '');

      expect(state.ai.settings.hostedWorkspace, isNull);
      expect(written.single.hostedWorkspace, isNull);
      expect(
        written.single.encode(),
        isEmpty,
        reason: 'unpinned states nothing, rather than stating null',
      );
      expect(w17.isStored(state, _aiGroup, 'hostedWorkspace'), isFalse);
    });

    testWidgets(
      'C84-13: a pin nothing is answering to is KEPT and named as stale',
      (tester) async {
        // The clause this todo turns on. A configuration made while the
        // editor was closed must not be erased for being unverifiable, and
        // the user has to be told WHY AI will not work — otherwise the answer
        // arrives later as `unreachable`, which reads as "VS Code is not
        // running".
        final state = _state(
          discover: () async => [_other],
          settings: const WebworkAiSettings(hostedWorkspace: 'webwork'),
        );
        addTearDown(state.dispose);
        await _show(tester, state);

        expect(
          await _offered(tester, state),
          contains('webwork: webwork (not answering now)'),
        );
        expect(
          w17.said(await w17.stateOf(tester, state, _aiGroup)),
          contains('webwork: not answering now. Kept'),
        );
        expect(
          state.ai.settings.hostedWorkspace,
          'webwork',
          reason: 'kept, not dropped',
        );
        expect(w17.valueOf(state, _aiGroup, 'hostedWorkspace'), 'webwork');
      },
    );

    testWidgets('C84-14: a workspace that comes back is no longer stale', (
      tester,
    ) async {
      var answering = <WebworkAiWorkspaceCandidate>[_other];
      final state = _state(
        discover: () async => answering,
        settings: const WebworkAiSettings(hostedWorkspace: 'webwork'),
      );
      addTearDown(state.dispose);
      await _show(tester, state);
      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        contains('not answering now'),
      );

      answering = [_other, _webwork];
      final result = await w17.runAction(
        tester,
        state,
        _aiGroup,
        'hostedWorkspace',
        'webwork.ai.rescan',
      );
      expect(result.outcome, ForgeActionOutcome.success);

      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        isNot(contains('not answering now')),
      );
      expect(
        await _offered(tester, state),
        contains('webwork: webwork — answering on port 19900'),
      );
    });

    testWidgets('C84-15: nothing answering says so, and is not an empty list', (
      tester,
    ) async {
      final state = _state(discover: () async => const []);
      addTearDown(state.dispose);
      await _show(tester, state);

      final status = await w17.stateOf(tester, state, _aiGroup);
      expect(status.level, ForgeStatusLevel.warning);
      expect(
        w17.said(status),
        contains('Start CLI Server'),
        reason:
            'the remedy, not just the symptom — the CLI server does not '
            'start with the editor',
      );
    });

    testWidgets('C84-16: two windows on one workspace offer ONE choice', (
      tester,
    ) async {
      // A pin selects a workspace and cannot tell two windows apart, so
      // offering the name twice would promise a choice it cannot express.
      // Which one is used, and that it was ambiguous, is the transport's own
      // notice to give (woneprpc83).
      final state = _state(
        discover: () async => const [
          WebworkAiWorkspaceCandidate(identity: 'webwork', port: 19900),
          WebworkAiWorkspaceCandidate(identity: 'webwork', port: 19901),
        ],
      );
      addTearDown(state.dispose);
      await _show(tester, state);

      expect(await _offered(tester, state), [
        'webwork: webwork — answering on ports 19900, 19901: two windows, '
            'and a pin cannot tell them apart',
      ]);
    });

    testWidgets('C84-17: a build with no hosted transport shows no tile', (
      tester,
    ) async {
      // The browser root starts no local process, so there is nothing to
      // discover and a picker would be a control that can never act.
      final state = _state();
      addTearDown(state.dispose);
      expect(state.configuration.isAvailable(_aiGroup), isFalse);
    });

    testWidgets(
      'C84-18: a refused write is said, and the choice still applies',
      (tester) async {
        // D3 §1.3 permits no plaintext copy, so before a P8 key exists there
        // is nowhere to keep settings. The edit is live and will not survive
        // a restart, which the user is entitled to know now rather than next
        // launch.
        final state = _state(
          discover: () async => [_webwork],
          persist: (_) async => false,
        );
        addTearDown(state.dispose);
        await _show(tester, state);

        await w17.setSetting(
          tester,
          state,
          _aiGroup,
          'hostedWorkspace',
          'webwork',
        );

        expect(
          state.ai.settings.hostedWorkspace,
          'webwork',
          reason: 'applied regardless',
        );
        expect(
          w17.said(await w17.stateOf(tester, state, _aiGroup)),
          contains('Applied, but not saved'),
        );
      },
    );

    testWidgets('C84-19: a scan that throws reads as "nothing answering"', (
      tester,
    ) async {
      // Discovery is a question. A machine with no editor running is the
      // ordinary answer, and a probe that failed looks the same to the user.
      final state = _state(discover: () async => throw StateError('no'));
      addTearDown(state.dispose);
      await _show(tester, state);

      expect(
        w17.said(await w17.stateOf(tester, state, _aiGroup)),
        contains('No VS Code window is answering.'),
      );
    });
  });
}
