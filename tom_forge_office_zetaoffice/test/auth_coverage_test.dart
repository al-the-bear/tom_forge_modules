// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the editor the module
// offers under Open With is declared in
// lib/resources/tom_forge_office_zetaoffice_auth.json, and nothing declared is
// unused. Its id is data (the editor choice's id), so it is named as used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_office_zetaoffice/tom_forge_office_zetaoffice.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_office_zetaoffice',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: [forgeEditorAuthId(ForgeZetaOfficeModule.choiceId)],
    );
  });
}
