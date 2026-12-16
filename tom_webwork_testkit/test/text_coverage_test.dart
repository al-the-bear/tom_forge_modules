// The shared carriers find every way Webwork's code names a text or an
// element, leave the non-user calls alone, and still refuse English in code.
import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_testkit/tom_webwork_testkit.dart';

void main() {
  test('WTKTEXT-1: a package that names its texts through every carrier is '
      'clean', () {
    final report = checkWebworkTextCoverage(
      'webwork_demo',
      packageRoot: 'test/fixtures/webwork_demo',
    );
    expect(report.findings, isEmpty, reason: '$report');
  });

  test('WTKTEXT-2: its elements are found by the auth carriers', () {
    final report = checkWebworkAuthCoverage(
      'webwork_demo',
      packageRoot: 'test/fixtures/webwork_demo',
    );
    expect(report.findings, isEmpty, reason: '$report');
  });

  test('WTKTEXT-3: without Webwork\'s carriers the same package reports its '
      'texts unused — the carriers are what finds them', () {
    final report = checkTextCoverage(
      'webwork_demo',
      packageRoot: 'test/fixtures/webwork_demo',
    );
    final named = report.findings.map((f) => '$f').join('\n');
    expect(named, contains('save.doneMessage'));
    expect(named, contains('save.countMessage'));
  });

  test('WTKTEXT-4: English in code is still refused', () {
    final report = checkWebworkTextCoverage(
      'literal_demo',
      packageRoot: 'test/fixtures/literal_demo',
    );
    expect(
      report.findings.map((f) => '$f'),
      contains(contains('Save the document')),
    );
  });
}
