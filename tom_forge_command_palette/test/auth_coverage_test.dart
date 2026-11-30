// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element its code names — a tomId, an action's title, an authId — is
// declared in lib/resources/tom_forge_command_palette_auth.json, and nothing declared is unused.
// A package whose code names no such element has no file.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_command_palette',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
    );
  });
}
