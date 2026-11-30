// The shell's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_shell_en.json, no entry is unused, every element
// has its type suffix and keys, parameters and placeholders match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    final report = checkTextCoverage(
      'tom_forge_shell',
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
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // Developer texts: Flutter's error context and the shell's own log.
        r'^ErrorDescription$',
        r'^_log$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Menlo',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Monaco',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'SF Mono',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Courier New',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Consolas',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Cascadia Code',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'DejaVu Sans Mono',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Liberation Mono',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Ubuntu Mono',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'JetBrains Mono',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/configuration/forge_shell_configuration.dart',
          text: 'Fira Code',
          reason: 'a font\'s name (a proper name)',
        ),
        AllowedLiteral(
          file: 'lib/src/defaults/stub_services.dart',
          text: 'Tom Forge',
          reason: 'the product\'s name (a proper name), the default appName',
        ),
        AllowedLiteral(
          file: 'lib/src/adapters/tom_forge_shell_module.dart',
          text: 'Shell',
          reason:
              'the key the kit lists the shell\'s shortcuts under '
              '(ForgeShortcutBinding.context), not a text of the shell',
        ),
      ],
    );
    expect(report.findings, isEmpty, reason: report.findings.join('\n'));
  });
}
