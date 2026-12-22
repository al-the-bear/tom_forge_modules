// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_configuration_ui_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_configuration_ui',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeConfigurationUiText',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'\b[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [r'^ForgeText\.literal$', r'^ErrorDescription$'],
      allowedLiterals: [
        for (final key in const ['Ctrl', 'Alt', 'Shift'])
          AllowedLiteral(
            file: 'lib/src/editors/key_capture.dart',
            text: key,
            reason: 'the name printed on a modifier key, as in every menu',
          ),
      ],
    );
  });
}
