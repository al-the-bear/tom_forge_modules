// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_pdf_pdfium_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_pdf_pdfium',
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
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // What failed, for the developers' report; never shown to the user.
        r'^forgePdfiumReport$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/forge_pdf_host.dart',
          text: 'Forge',
          reason:
              'the product\'s name, the author written into an annotation '
              'when the system names no user (document data, not a text)',
        ),
      ],
    );
  });
}
