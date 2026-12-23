// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_documents_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

void main() {
  test('texts and code agree', () {
    final report = checkWebworkTextCoverage('tom_webwork_documents');
    expect(report.findings, isEmpty, reason: report.findings.join('\n'));
  });
}
