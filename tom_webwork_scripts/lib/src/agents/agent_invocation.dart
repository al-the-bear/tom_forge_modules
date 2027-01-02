/// The D35 §5.4 residual-risk statement, and the D35 §5.1 invocations Webwork
/// mints.
///
/// The invocation record is `tom_core_agentic`'s `agent_tools.dart` [AgentInvocation]: consent
/// is minted, not configured, and its one origin is `local-agent`. What is
/// Webwork's is the statement a grant is checked against
/// ([webworkAgentExecutionGrant]) and where an invocation's scope and budgets
/// come from — the D35 §10 `agentTools` settings.
library;

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_core_agentic/agent_tools.dart';

import 'agent_scope.dart';
import '../texts/scripts_text.dart';

/// D35 §5.4 — the statement a user MUST be shown where script execution is
/// granted, and that the product documentation carries.
///
/// **The one place it is written** is this package's resource file
/// (`lib/resources/tom_webwork_scripts_en.json`, `agents.residualRiskMessage`),
/// and every language's file beside it: the grant affordance renders this
/// reference in the user's language, and
/// [webworkAgentInvocationWithScriptExecution] refuses to mint a grant unless
/// handed exactly the text that rendering gave. D35 §5.4 forbids rewording it
/// to imply a guarantee, and the D32 §4.3.2 framing audit, which elsewhere
/// forbids the words it has to use, names that entry as the one place those
/// words are the honest ones — and fails if they stop being said.
const ForgeText webworkAgentResidualRiskStatement = WebworkScriptsText(
  'agents.residualRiskMessage.text',
);

/// The grant script execution is checked against, in the words [text] gives
/// the statement (the application's resolver): [AgentInvocation.withExecution]
/// mints only when handed exactly that text.
AgentExecutionGrant webworkAgentExecutionGrant(
  String Function(ForgeText text) text,
) => AgentExecutionGrant(text(webworkAgentResidualRiskStatement));

/// An invocation without script execution — the ordinary one.
///
/// [scope], when not stated, is what `agentTools.defaultScope` says
/// (D35 §10): its `allowWrite` and `allowedTypes`, any id. The budgets are the
/// settings' script step and time budgets.
AgentInvocation webworkAgentInvocation({
  WebworkAgentToolSettings settings = WebworkAgentToolSettings.defaults,
  AgentScope? scope,
}) => AgentInvocation.mint(
  scope: scope ?? webworkDefaultScopeOf(settings),
  stepBudget: settings.scriptStepBudget,
  timeBudget: settings.scriptTimeBudget,
);

/// An invocation **with** script execution — the explicit, per-invocation user
/// act of D35 §5.2.
///
/// [residualRiskShown] must be [webworkAgentResidualRiskStatement] in the
/// words [text] gives it, exactly: the affordance that granted consent passes
/// the text it showed, resolved with the same resolver.
AgentInvocation webworkAgentInvocationWithScriptExecution({
  required String residualRiskShown,
  WebworkAgentToolSettings settings = WebworkAgentToolSettings.defaults,
  AgentScope? scope,
  String Function(ForgeText text) text = webworkUnresolvedText,
}) => AgentInvocation.withExecution(
  grant: webworkAgentExecutionGrant(text),
  residualRiskShown: residualRiskShown,
  scope: scope ?? webworkDefaultScopeOf(settings),
  stepBudget: settings.scriptStepBudget,
  timeBudget: settings.scriptTimeBudget,
);

/// The scope `agentTools.defaultScope` mints (D35 §10): its write and type
/// grants, any id — an id set names one document's sections and is the
/// invocation's to state, never a device setting's.
AgentScope webworkDefaultScopeOf(WebworkAgentToolSettings settings) =>
    webworkScope(
      allowWrite: settings.defaultScope.allowWrite,
      allowedTypes: settings.defaultScope.allowedTypes,
    );
