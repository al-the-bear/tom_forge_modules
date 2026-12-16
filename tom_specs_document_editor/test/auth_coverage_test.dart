// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every element the code
// grades is declared in lib/resources/tom_specs_document_editor_auth.json,
// and every declared element is graded.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_specs_document_editor',
      carriers: const [
        TextIdCarrier.call(r'\btexts\.text', includesKey: true),
        TextIdCarrier.call(r'\btexts\.auth'),
        // The tree's helpers: an element's grade, and whether it is locked.
        TextIdCarrier.call(r'\b_grade'),
        TextIdCarrier.call(r'\b_locked'),
      ],
    );
  });
}
