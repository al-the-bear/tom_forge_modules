// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_spreadsheets_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_webwork_spreadsheets',
      carriers: const [
        ...TextIdCarrier.standard,
        // A reference that resolves to nothing, read through a TomTexts.
        TextIdCarrier.call(r'\b_texts\.text', includesKey: true),
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/sheet_section_view.dart',
          text: 'Edit cell {}',
          reason:
              'an undo-history label, worded in code as every D2 mutation '
              'label of the document model is; they move to text references '
              'together with core\'s texts (webwork 05d_woneb3)',
        ),
        AllowedLiteral(
          file: 'lib/src/sheet_section_view.dart',
          text: 'Resize columns',
          reason:
              'an undo-history label, worded in code as every D2 mutation '
              'label of the document model is; they move to text references '
              'together with core\'s texts (webwork 05d_woneb3)',
        ),
      ],
    );
  });
}
