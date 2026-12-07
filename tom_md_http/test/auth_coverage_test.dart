// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The HTTP document
// provider shows nothing and has no element to declare; its authorization
// file is empty, and this test keeps it so.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_md_http',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
      ],
    );
  });
}
