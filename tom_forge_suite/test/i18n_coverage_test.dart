// The suite's own texts and its code agree (the workspace guideline
// i18n.md section 7): every id the code names is in
// lib/resources/tom_forge_suite_en.json, no entry is unused, every element has
// its type suffix and keys, parameters match, and no user-visible literal is
// left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_suite',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(r'\b_text', includesKey: true),
        TextIdCarrier.call(r'\btexts\.text', includesKey: true),
      ],
      nonUserCalls: const [
        r'^debugPrint$',
        r'\.appendLine$',
        r'^_logActiveEditor$',
        r'^StateError$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/app.dart',
          text: 'Tom Forge',
          reason: 'the product\'s name (i18n.md section 9)',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_suite.dart',
          text: 'Tom Forge',
          reason: 'the product\'s name (i18n.md section 9)',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_app_module.dart',
          text: 'Tom Forge',
          reason: 'the product\'s name (i18n.md section 9)',
        ),
      ],
    );
  });
}
