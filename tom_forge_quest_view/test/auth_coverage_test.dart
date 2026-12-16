// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md): every element the code grades
// or draws by id is declared in lib/resources/tom_forge_quest_view_auth.json,
// and every declaration is used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_quest_view',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
        TextIdCarrier.namedArgument('tomId'),
      ],
    );
  });
}
