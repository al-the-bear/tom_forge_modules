// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_structure_en.json, no entry is unused,
// parameters match, and no user-visible literal is left in lib/.
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

void main() {
  test('texts and code agree', () {
    expectWebworkTextCoverage('tom_webwork_structure');
  });
}
