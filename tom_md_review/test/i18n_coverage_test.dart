/// `tom_md_review` has no texts of its own: its one refusal is a line-edit
/// refusal in `tom_md_editor`'s words (`lineEdit.markMissingMessage`), and
/// the marks it decides are the document's (the workspace guideline
/// `i18n.md`).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('no texts: no resource file and no user-visible literal', () {
    expect(
        File('lib/resources/tom_md_review_en.json').existsSync(), isFalse);
    final findings = [
      for (final finding in checkTextCoverage(
        'tom_md_review',
        nonUserCalls: const [r'^debugPrint$'],
      ).findings)
        // The one finding a package without texts has: its file is missing.
        if (finding.kind != TextCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
