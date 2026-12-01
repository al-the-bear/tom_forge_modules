// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the chat view and the
// two editors are declared in lib/resources/tom_forge_agentic_auth.json,
// and nothing declared is unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_agentic',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
      ],
    );
  });
}
