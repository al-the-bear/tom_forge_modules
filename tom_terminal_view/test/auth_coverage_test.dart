// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The terminal view has
// no element of its own to declare: the terminal it shows is the shell's
// input and output, and its host grades the view it sits in.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_terminal_view',
      carriers: const [TextIdCarrier.call(r'\btexts\.text', includesKey: true)],
    );
  });
}
