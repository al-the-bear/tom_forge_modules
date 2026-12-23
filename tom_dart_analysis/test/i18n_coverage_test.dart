/// `tom_dart_analysis` has no texts of its own: the script editor it scopes
/// is `tom_dart_editor`'s, and its analyzer messages are runtime texts (the
/// workspace guideline `i18n.md`).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('no texts: no resource file and no user-visible literal', () {
    expect(
        File('lib/resources/tom_dart_analysis_en.json').existsSync(), isFalse);
    final findings = [
      for (final finding in checkTextCoverage(
        'tom_dart_analysis',
        nonUserCalls: const [r'^debugPrint$'],
        allowedLiterals: const [
          AllowedLiteral(
            file: 'lib/src/summary_analysis_adapter.dart',
            text: 'String',
            reason:
                "Dart's own type name, compared with and written as code, never translated",
          ),
          AllowedLiteral(
            file: 'lib/src/summary_analysis_adapter.dart',
            text: 'List',
            reason:
                "Dart's own type name, compared with and written as code, never translated",
          ),
          AllowedLiteral(
            file: 'lib/src/summary_analysis_adapter.dart',
            text: 'Map',
            reason:
                "Dart's own type name, compared with and written as code, never translated",
          ),
          AllowedLiteral(
            file: 'lib/src/summary_analysis_adapter.dart',
            text: ' Function',
            reason:
                "Dart's own type name, compared with and written as code, never translated",
          ),
          AllowedLiteral(
            file: 'lib/src/syntax_highlighter.dart',
            text: 'Function',
            reason:
                "Dart's own type name, compared with and written as code, never translated",
          ),
        ],
      ).findings)
        // The one finding a package without texts has: its file is missing.
        if (finding.kind != TextCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
