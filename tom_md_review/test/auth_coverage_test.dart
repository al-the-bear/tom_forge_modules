/// `tom_md_review` draws no protectable element of its own (the
/// workspace guideline `ui_authorization.md`): it edits through
/// `tom_md_editor`'s controller, graded as that package declares.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test(
      'no protectable element: no authorization file, and the code names '
      'none', () {
    expect(File('lib/resources/tom_md_review_auth.json').existsSync(),
        isFalse);
    final findings = [
      for (final finding in checkAuthCoverage('tom_md_review').findings)
        if (finding.kind != AuthCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
