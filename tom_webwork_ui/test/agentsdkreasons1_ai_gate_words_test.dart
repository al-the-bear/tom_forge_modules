/// agentsdkreasons1 — the AI gate carries values up to the shell: the
/// controller words the provider's `unavailability` (tom_tool_installer_ui),
/// and keeps a far end's own sentence where the provider has no values.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_tool_installer/tom_tool_installer.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

class _Provider extends LlmProvider {
  _Provider({this.unavailability, this.unavailableReason});

  @override
  String get id => 'provider';

  @override
  bool get isAvailable => false;

  @override
  final LlmUnavailability? unavailability;

  @override
  final String? unavailableReason;

  @override
  LlmCapabilities get capabilities => LlmCapabilities.none;

  @override
  Stream<LlmEvent> run(LlmRequest request) => const Stream.empty();
}

const _tooOld = LlmUnavailability([
  LlmUnavailableTransport(
    transportId: 'standalone-node',
    cause: AgentSdkMessage(AgentSdkMessageCode.nodeTooOld, {
      'path': '/usr/local/bin/node',
      'major': 16,
      'floor': 20,
    }),
  ),
]);

const _tooOldWords =
    'AI features are unavailable: "/usr/local/bin/node" is Node 16, and the '
    'AI server needs Node 20 or newer — the Agent SDK runs the Claude Code CLI '
    'on it, and older runtimes cannot parse it. Upgrade Node, or point the '
    'setting at a newer installation.';

void main() {
  group('agentsdkreasons1 the AI gate in the shell', () {
    test('AGENTSDKREASONS1-W1: the reason is the provider\'s unavailability, '
        'worded', () {
      final ai = WebworkAiController(
        provider: _Provider(
          unavailability: _tooOld,
          unavailableReason: 'agentSdk.nodeTooOld (...)',
        ),
      );
      addTearDown(ai.dispose);
      expect(ai.unavailableReason, _tooOldWords);
      expect(ai.statusReason, _tooOldWords);
    });

    test('AGENTSDKREASONS1-W2: without values, the far end\'s own '
        'sentence', () {
      final ai = WebworkAiController(
        provider: _Provider(unavailableReason: 'the editor is closed'),
      );
      addTearDown(ai.dispose);
      expect(ai.unavailableReason, 'the editor is closed');
    });

    test('AGENTSDKREASONS1-W3: a notice while the gate is shut is worded from '
        'the unavailability, not shown in its developer form', () async {
      final notices = StreamController<String>();
      addTearDown(notices.close);
      final ai = WebworkAiController(
        provider: _Provider(unavailability: _tooOld),
        notices: notices.stream,
      );
      addTearDown(ai.dispose);
      notices.add('AI features are unavailable: agentSdk.nodeTooOld (...).');
      await pumpEventQueue();
      expect(ai.pendingNotice, _tooOldWords);
    });
  });
}
