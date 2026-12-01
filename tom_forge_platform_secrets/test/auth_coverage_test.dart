// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The platform secret
// store shows nothing and has no element to declare; its resource files are
// empty, and this test keeps them so.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_platform_secrets',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
      ],
    );
  });
}
