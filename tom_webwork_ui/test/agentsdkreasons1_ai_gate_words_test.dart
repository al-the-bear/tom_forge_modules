/// agentsdkreasons1, agentsdkreasons2 — the AI gate carries values up to the
/// shell: the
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

    test(
      'AGENTSDKREASONS2-W3: a notice is the value it carries, worded: an '
      'unavailability, a transport\'s message, or its own sentence',
      () async {
        final notices = StreamController<Object>();
        addTearDown(notices.close);
        final ai = WebworkAiController(
          provider: _Provider(unavailability: _tooOld),
          notices: notices.stream,
        );
        addTearDown(ai.dispose);
        notices.add(_tooOld);
        await pumpEventQueue();
        expect(ai.pendingNotice, _tooOldWords);
        ai.clearNotice();

        notices.add(
          const AgentSdkMessage(AgentSdkMessageCode.vsCodeWorkspaceAmbiguous, {
            'count': 2,
            'workspace': 'webwork',
            'ports': [19900, 19901],
            'port': 19900,
          }),
        );
        await pumpEventQueue();
        expect(
          ai.pendingNotice,
          startsWith('2 VS Code windows report the workspace "webwork"'),
        );
        ai.clearNotice();

        notices.add('a far end\'s own words');
        await pumpEventQueue();
        expect(ai.pendingNotice, "a far end's own words");
      },
    );

    test('AGENTSDKREASONS2-W4: a failed request with a value is worded from '
        'it', () {
      final ai = WebworkAiController(provider: _Provider());
      addTearDown(ai.dispose);
      expect(
        ai.describeFailure(
          const LlmTransportException(
            LlmErrorKind.unreachable,
            'agentSdk.noServerReachable',
            transportId: 'standalone-node',
            cause: AgentSdkMessage(AgentSdkMessageCode.noServerReachable),
          ),
        ),
        'No AI server could be reached.',
      );
    });
  });
}
