// The package's texts and its code agree (the workspace guideline i18n.md
// section 7).
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_contacts_editor',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [r'^ForgeText\.literal$'],
    );
  });
}
