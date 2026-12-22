/// Every protectable element of `tom_md_docspecs` is declared in
/// `lib/resources/tom_md_docspecs_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_md_docspecs',
      carriers: const [
        TextIdCarrier.call(r'\b_?texts\.auth'),
        TextIdCarrier.call(r'\b_?texts\.(text|word)', includesKey: true),
        TextIdCarrier.call(r'\b_?texts\.count'),
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
      ],
    );
  });
}
