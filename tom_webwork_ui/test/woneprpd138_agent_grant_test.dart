/// woneprpd138 — the D35 §5.2 grant is a per-invocation act that shows the
/// §5.4 statement, and the §10 `agentTools` section carries the budgets.
library;

// Section references: D35

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeBoolSetting;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;
import 'woneprpc108_script_controller_test.dart' show FakeScriptHost;
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

WebworkAppState _state({
  WebworkScriptHost? host,
  Future<bool> Function(WebworkAgentToolSettings)? persist,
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
    ai: WebworkAiController(persistAgentToolSettings: persist),
    scripts: WebworkScriptController(host: host),
  );
}

/// A button that asks for the grant, recording the answer.
class _Asker extends StatelessWidget {
  const _Asker({required this.ai, required this.answers});

  final WebworkAiController ai;
  final List<AgentInvocation?> answers;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () async =>
        answers.add(await showWebworkScriptExecutionGrant(context, ai)),
    child: const Text('ask'),
  );
}

void main() {
  group('WONEPRPD138 the grant', () {
    Future<List<AgentInvocation?>> ask(
      WidgetTester tester,
      WebworkAiController ai,
      Key choice,
    ) async {
      final answers = <AgentInvocation?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _Asker(ai: ai, answers: answers),
          ),
        ),
      );
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('webwork-script-execution-grant')),
        findsOneWidget,
      );
      final shown = tester.widget<Text>(
        find.byKey(const Key('webwork-script-execution-risk')),
      );
      expect(
        shown.data,
        webworkResolveText(webworkAgentResidualRiskStatement),
        reason: '§5.4: shown where it is granted, in its own words',
      );
      await tester.tap(find.byKey(choice));
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('WONEPRPD138-U1: allowing mints a grant for this action only', (
      tester,
    ) async {
      final ai = WebworkAiController(
        agentToolSettings: const WebworkAgentToolSettings(scriptStepBudget: 9),
      );
      addTearDown(ai.dispose);
      final answers = await ask(
        tester,
        ai,
        const Key('webwork-script-execution-allow'),
      );
      final granted = answers.single!;
      expect(granted.allowExecution, isTrue);
      expect(granted.stepBudget, 9);

      // The next ordinary entry is not granted: nothing was remembered.
      expect(ai.mintInvocation().allowExecution, isFalse);
    });

    testWidgets('WONEPRPD138-U2: declining mints nothing', (tester) async {
      final ai = WebworkAiController();
      addTearDown(ai.dispose);
      final answers = await ask(
        tester,
        ai,
        const Key('webwork-script-execution-deny'),
      );
      expect(answers.single, isNull);
    });
  });

  group('WONEPRPD138 the agents tile', () {
    const agents = WebworkConfigurationIds.agentTools;

    testWidgets('WONEPRPD138-U3: the budgets are absent with no script host '
        '(the tile stays, for its master switch — woneqr53)', (tester) async {
      final state = _state();
      addTearDown(state.dispose);
      expect(state.configuration.isAvailable(agents), isTrue);
      await w17.pumpTile(tester, state, agents);
      expect(w17.isShown(state, agents, 'enabled'), isTrue);
      expect(w17.isShown(state, agents, 'scriptSteps'), isFalse);
      expect(w17.isShown(state, agents, 'scriptSeconds'), isFalse);
      expect(find.text('Most changes per run'), findsNothing);
    });

    testWidgets(
      'WONEPRPD138-U4: states the residual risk and applies the budgets',
      (tester) async {
        final written = <WebworkAgentToolSettings>[];
        final state = _state(
          host: FakeScriptHost(),
          persist: (settings) async {
            written.add(settings);
            return true;
          },
        );
        addTearDown(state.dispose);
        await w17.pumpTile(tester, state, agents);

        expect(
          w17.said(await w17.stateOf(tester, state, agents)),
          webworkResolveText(webworkAgentResidualRiskStatement),
        );
        // §5.2: consent is not a setting, so no switch grants it — the two
        // switches are the §10 master switch and the default scope.
        final switches = [
          for (final setting in w17.descriptionOf(agents).settings)
            if (setting is ForgeBoolSetting &&
                w17.isShown(state, agents, setting.id))
              setting,
        ];
        expect([for (final s in switches) s.id], ['enabled', 'allowWrite']);
        for (final setting in switches) {
          expect(
            webworkConfigurationTextScope().resolve(setting.label),
            isNot(contains('script')),
          );
        }

        await w17.setSetting(tester, state, agents, 'scriptSteps', 25);
        await w17.setSetting(tester, state, agents, 'scriptSeconds', 4);

        const expected = WebworkAgentToolSettings(
          scriptStepBudget: 25,
          scriptTimeBudget: Duration(seconds: 4),
        );
        expect(written.last, expected);
        expect(state.ai.agentToolSettings, expected);
        expect(
          state.ai.mintInvocation().timeBudget,
          const Duration(seconds: 4),
        );
      },
    );

    testWidgets('WONEPRPD138-U5: a budget of zero is refused, not applied', (
      tester,
    ) async {
      final state = _state(host: FakeScriptHost());
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, agents);
      expect(
        await w17.setSetting(tester, state, agents, 'scriptSteps', 0),
        isNotNull,
      );
      expect(state.ai.agentToolSettings, WebworkAgentToolSettings.defaults);
    });
  });
}
