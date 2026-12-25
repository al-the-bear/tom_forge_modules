// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element its code names — an action's title, a graded id — is declared in
// lib/resources/tom_area_layout_auth.json, and nothing declared is unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_area_layout',
      carriers: const [
        TextIdCarrier.call(r'\bTomAreaLayoutText', includesKey: true),
        TextIdCarrier.call(r'\b([tT]extScope|texts)\.auth'),
        TextIdCarrier.namedArgument('id'),
      ],
    );
  });
}
