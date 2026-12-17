// The suite's own authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the application
// module's actions are declared in lib/resources/tom_forge_suite_auth.json,
// graded by the shell's central check through each action's title.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_suite',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b_text', includesKey: true),
        TextIdCarrier.call(r'\btexts\.text', includesKey: true),
      ],
    );
  });
}
