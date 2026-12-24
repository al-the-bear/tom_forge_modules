/// webwork 05d_woneb22 — the shell words "not configured" in its own texts:
/// `tom_llm` only says so as a value (`LlmProvider.isConfigured`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

void main() {
  group('the AI controller and an unconfigured build', () {
    test('WONEB22-UI-1: the disabled control says "not configured" from the '
        'resource file; the status line says nothing', () {
      final ai = WebworkAiController();
      addTearDown(ai.dispose);
      expect(ai.isAvailable, isFalse);
      expect(ai.unavailableReason, 'AI is not configured in this build.');
      expect(ai.statusReason, isNull);
    });

    test('WONEB22-UI-2: a configured provider\'s own reason is shown as it is, '
        'on the control and the status line', () {
      final ai = WebworkAiController(
        provider: const LlmUnavailableProvider(
          unavailableReason: 'far end down',
        ),
      );
      addTearDown(ai.dispose);
      expect(ai.unavailableReason, 'far end down');
      expect(ai.statusReason, 'far end down');
    });
  });
}
