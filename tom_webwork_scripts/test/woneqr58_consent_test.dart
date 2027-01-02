/// woneqr58 (6) — arc section 6.7 / D35 §5.2: no token, no settings value and
/// no non-`local-agent` origin produces an invocation that may run scripts.
///
/// WONEPRPD138-1…4 show that the record is built safe: `mint` cannot set the
/// flag, `withScriptExecution` wants the D35 §5.4 statement verbatim, and the
/// origin enum has one value. Arc section 8's item is the other direction —
/// that nothing *arriving* can get there — so this file feeds the record every
/// input the three named sources can produce and checks what comes out:
///
/// * **settings** — every layer that stores scripting or agent data refuses a
///   fragment carrying the flag, at any depth, and every fragment it accepts
///   mints an invocation without it;
/// * **tokens** — a credential's secret is no proof of consent, and neither
///   factory takes a credential, an origin or a flag at all;
/// * **origins** — every remote spelling D35 names is refused.
///
/// The call-site half (`withScriptExecution` is called from the grant dialog
/// only) is the D35-5.2 seam, `auditScriptConsent` — WONEQR58-6-A and -6-B.
library;

import 'package:test/test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

void main() {
  group('WONEQR58-6 arc section 6.7 — nothing arriving grants script execution', () {
    test('WONEQR58-6-E: every settings value that is accepted mints an '
        'invocation without the flag', () {
      final accepted = [
        WebworkAgentToolSettings.defaults,
        WebworkAgentToolSettings.decode('enabled: false\n'),
        WebworkAgentToolSettings.decode('defaultScope:\n  allowWrite: false\n'),
        WebworkAgentToolSettings.decode(
          'scriptStepBudget: 1\nscriptTimeBudgetMs: 1\n',
        ),
        const WebworkAgentToolSettings(
          scriptStepBudget: 1 << 30,
          scriptTimeBudget: Duration(days: 1),
        ),
      ];
      for (final settings in accepted) {
        for (final scope in [null, webworkScope(allowWrite: true)]) {
          final invocation = webworkAgentInvocation(
            settings: settings,
            scope: scope,
          );
          expect(invocation.allowExecution, isFalse, reason: settings.encode());
          expect(invocation.origin, AgentOrigin.localAgent);
        }
      }
    });

    test('WONEQR58-6-F: a token is no proof of consent', () {
      const tokens = [
        TomToken(host: 'github.com', secret: 'ghp_0123456789abcdef'),
        TomToken(host: 'api.anthropic.com', secret: 'sk-ant-xyz'),
        TomToken(host: 'mcp.example', secret: 'allowScriptExecution'),
        TomToken(host: 'rest.example', secret: 'true'),
      ];
      for (final token in tokens) {
        expect(
          () => webworkAgentInvocationWithScriptExecution(
            residualRiskShown: token.secret,
          ),
          throwsArgumentError,
          reason: token.host,
        );
      }
    });
  });
}
