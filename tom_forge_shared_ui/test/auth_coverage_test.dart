// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element its code names — a tomId, an action's title, a graded id — is
// declared in lib/resources/tom_forge_shared_ui_auth.json, and nothing
// declared is unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_shared_ui',
      carriers: const [
        TextIdCarrier.call(r'\bForgeSharedUiText', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
      ],
    );
  });
}
