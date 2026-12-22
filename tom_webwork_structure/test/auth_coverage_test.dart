// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). tom_webwork_structure
// is pure Dart and draws no element: it has no _auth.json and names no
// element, which this check holds.
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectWebworkAuthCoverage('tom_webwork_structure');
  });
}
