// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The tiles grade the
// elements of the modules whose descriptions they show
// (`configuration.<description>Panel` and its settings, ids built from
// data); the package names no element of its own, so it has no file.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_configuration_ui',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
    );
  });
}
