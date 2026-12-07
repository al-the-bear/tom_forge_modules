// The example's own authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): its Save action is
// declared in lib/resources/tom_forge_single_window_example_auth.json, graded
// by the kit through the action's title.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_single_window_example',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b(textScope|texts)\.text', includesKey: true),
      ],
    );
  });
}
