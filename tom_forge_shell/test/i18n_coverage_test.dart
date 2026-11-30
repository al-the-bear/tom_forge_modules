// The shell's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_shell_en.json, no entry is unused, every element
// has its type suffix and keys, parameters and placeholders match, and no
// user-visible literal is left in the chrome.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The folders whose texts are not moved yet: the settings page, the
/// services and the default implementations (tom_forge
/// `forgeintl10_akßo-intl-shell-settings-services`, which removes this
/// list). A literal there is not held against the chrome.
const _notMigratedYet = [
  'lib/src/configuration/',
  'lib/src/defaults/',
  'lib/src/services/',
];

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
      nonUserCalls: const [r'^ForgeText\.literal$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/adapters/tom_forge_shell_module.dart',
          text: 'Shell',
          reason:
              'the key the kit lists the shell\'s shortcuts under '
              '(ForgeShortcutBinding.context), not a text of the shell',
        ),
      ],
    );
    final findings = [
      for (final finding in report.findings)
        if (!(finding.kind == TextCoverageKind.literal &&
            _notMigratedYet.any(finding.file.startsWith)))
          finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
