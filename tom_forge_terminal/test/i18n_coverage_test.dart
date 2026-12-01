// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_terminal_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_terminal',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [r'^ForgeText\.literal$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/forge_terminal_module.dart',
          text: 'Terminal',
          reason:
              'the placement group\'s key, which joins views into one tab '
              '(its title is groupTitle)',
        ),
        AllowedLiteral(
          file: 'lib/src/default_terminal_manager.dart',
          text: 'echo hello',
          reason:
              'a shell command the process-free fallback answers, not a text',
        ),
      ],
    );
  });
}
