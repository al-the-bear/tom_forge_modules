import 'package:tom_core_agentic/agent_tools.dart';

import 'document.dart';

/// The atomic scope over [documents] (D13 §7): nested D2 §7 asynchronous
/// groups, outermost first, so a throw anywhere rolls every one of them back.
///
/// What a proposal outside an agent run — an editor AI action — is kept or
/// discarded through by [AgentPreviewThenApply.run].
AgentAtomicScope webworkAtomicOver(List<WebworkDocument> documents) =>
    (label, body) {
      Future<void> nest(int i) => i == documents.length
          ? body()
          : documents[i].runGroupAsync(label, () => nest(i + 1));
      return nest(0);
    };
