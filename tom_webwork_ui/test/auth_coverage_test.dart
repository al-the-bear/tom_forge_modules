// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8): the attachment view's two actions
// and the section editors (`editors.<type>Editor`) are declared in
// lib/resources/tom_webwork_ui_auth.json.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectWebworkAuthCoverage('tom_webwork_ui');
  });
}
