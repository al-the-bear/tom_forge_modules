// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8): the attachment view's two actions
// are declared in lib/resources/tom_webwork_ui_auth.json.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage('tom_webwork_ui');
  });
}
