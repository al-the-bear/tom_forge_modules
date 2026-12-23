// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_core_en.json, no entry is unused, every element
// has its type suffix and keys, parameters match, and no user-visible
// literal is left in lib/.
import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_core',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeCoreText',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // ForgeConfigurationDescription.problems: for the author of a
        // description, never shown to a user.
        r'^out\.add$',
        // The quality gates are a test harness's report.
        r'^ForgeQualityGate$',
        r'^ForgeGateResult$',
      ],
      allowedLiterals: [
        for (final name in const [
          'File System',
          'Module',
          'Config',
          'Editor',
          'Shortcut',
          'Unknown',
        ])
          AllowedLiteral(
            file: 'lib/src/types/forge_error_codes.dart',
            text: name,
            reason:
                'the category of an error code (ForgeErrorCodes.categoryFor), '
                'a label of logs and reports, not a text of the screen',
          ),
        AllowedLiteral(
          file: 'lib/src/types/forge_diagnostic.dart',
          text: 'DiagnosticSummary(E:{} W:{} I:{} H:{})',
          reason: 'toString, for developers',
        ),
      ],
    );
  });
}
