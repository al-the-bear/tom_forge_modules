// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). A pure-Dart core
// draws nothing: its code names no interactive element, so it has no
// lib/resources/tom_forge_core_auth.json, and this test holds it to that.
import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_core',
      carriers: const [
        TextIdCarrier.call(r'\bForgeCoreText', includesKey: true),
      ],
    );
  });
}
