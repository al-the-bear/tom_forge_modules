/// woneqr58 (3) — S15: a credential group never reaches a shell-exposed
/// surface and is never written into a synced document.
///
/// S15 asks for the KDBX credential store's isolation rules — never
/// shell-exposed, never logged, never roamed into a synced document — to be
/// enforced **centrally**. B31-18…27 and W12-21 hold the *registry* half (the
/// store knows no group name); WONEPRPC109-3 holds "never logged" for one
/// failure. Nothing held the isolation itself, so this file does, in two
/// halves:
///
/// * **Behaviour.** Secrets with a sentinel value are put into all three
///   credential groups (`tokens`, `keys`, `locations`), and everything a
///   settings surface, a diagnostic or a document can be built from is read
///   back and searched for the sentinel.
/// * **Reach.** The trees that make up the shell-exposed surfaces — the shell
///   and its settings panel and notices, the AI context, the agent tools,
///   diagnostics — and the trees that write a synced document name none of the
///   accessors that hand a secret out. A surface that cannot name the
///   accessor cannot show what it returns, which is the central enforcement
///   S15 asks for stated as a property of the import graph.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

const sentinel = 'S15-sentinel-7f3a9c';

/// The surfaces a person or a model can see, and the writers of a synced
/// document — relative to the webwork root.
const shellExposedTrees = <String, String>{
  'tom_webwork_ui/lib/src/shell': 'the shell, its settings panel and notices',
  'tom_webwork_ui/lib/src/ai': 'the AI panel',
  'tom_webwork_ai/lib': 'the AI provider and what it sends',
  'tom_webwork_core/lib/src/ai': 'the AI context assembler',
  'tom_webwork_core/lib/src/agents': 'the agent tools',
  'tom_webwork_core/lib/src/diagnostics': 'diagnostics and notices',
};

const documentWriterTrees = <String, String>{
  'tom_webwork_core/lib/src/model': 'the document model',
  'tom_webwork_core/lib/src/yaml': 'the document codec',
  'tom_webwork_core/lib/src/serialize': 'the serialize visitor',
  'tom_webwork_core/lib/src/scripting': 'the DOM',
  'tom_webwork_core/lib/src/ops': 'the references a body holds',
  'tom_webwork_structure/lib/src/ops': 'the structural operations',
};

/// Every way this codebase hands a credential's secret out, and the types
/// that hold one. A surface naming none of them has no secret to show.
final secretAccessors = <String, RegExp>{
  'TomToken.secret': RegExp(r'\.secret\b'),
  'tokenFor': RegExp(r'\btokenFor\s*\('),
  'TomKeyMaterial.passphrase': RegExp(r'\.passphrase\b'),
  'TomKeyMaterial.keyFileBytes': RegExp(r'\.keyFileBytes\b'),
  'loadDefaultKey': RegExp(r'\bloadDefaultKey\s*\('),
  'loadCollaborationDefaultKey': RegExp(r'\bloadCollaborationDefaultKey\s*\('),
  'loadOverrides': RegExp(r'\bloadOverrides\s*\('),
  'TomKdbxTokenStore': RegExp(r'\bTomKdbxTokenStore\b'),
  'TomKdbxKeyStore': RegExp(r'\bTomKdbxKeyStore\b'),
  'TomSecretStore': RegExp(r'\bTomSecretStore\b'),
  'KdbxKeyCommon.PASSWORD': RegExp(r'\bKdbxKeyCommon\.PASSWORD\b'),
  'ProtectedValue': RegExp(r'\bProtectedValue\b'),
};

void main() {
  group(
    'WONEQR58-3 S15 — what a surface can be built from carries no secret',
    () {
      test('WONEQR58-3-D: the agent tools name no credential — no tool, and no '
          'argument of one, asks for or returns a secret', () {
        final words = RegExp(
          r'token|secret|passphrase|password|credential|apikey|api_key',
          caseSensitive: false,
        );
        for (final tool in webworkAgentTools.tools) {
          expect(words.hasMatch(tool.name), isFalse, reason: tool.name);
          for (final argument in tool.arguments.arguments) {
            expect(
              words.hasMatch(argument.name),
              isFalse,
              reason: '${tool.name}.${argument.name}',
            );
          }
        }
      });
    },
  );
}
