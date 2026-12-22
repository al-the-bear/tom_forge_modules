// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_shared_ui_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_shared_ui',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeSharedUiText',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\b[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        r'(Error|Exception)\.[a-z]\w*$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/context_menu/forge_context_menu.dart',
          text: 'forge submenu anchor',
          reason: "an Expando's debug name, for developers",
        ),
      ],
    );
  });
}
