// The package's texts and its code agree (the workspace guideline i18n.md
// section 7).
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_section_documents',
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
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/section_document.dart',
          text: 'ForgeSectionDocumentCancelled: no key for {}',
          reason:
              "an exception's developer message (toString); the user is told "
              'nothing when the key prompt is cancelled',
        ),
      ],
    );
  });
}
