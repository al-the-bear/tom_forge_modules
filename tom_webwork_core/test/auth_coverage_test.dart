// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). tom_webwork_core is
// pure Dart and draws no element: it has no _auth.json and names no element,
// which this check holds.
@Timeout(Duration(minutes: 4))
library;

import 'package:test/test.dart';

import 'support/webwork_coverage_process.dart';

void main() {
  test('authorization declarations and code agree', () async {
    await expectCoreCoverage('auth');
  });
}
