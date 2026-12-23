/// `tom_dart_analysis` draws no protectable element of its own (the
/// workspace guideline `ui_authorization.md`): the editor it scopes is
/// graded as `tom_dart_editor` declares.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test(
      'no protectable element: no authorization file, and the code names '
      'none', () {
    expect(File('lib/resources/tom_dart_analysis_auth.json').existsSync(),
        isFalse);
    final findings = [
      for (final finding in checkAuthCoverage('tom_dart_analysis').findings)
        if (finding.kind != AuthCoverageKind.shape) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
