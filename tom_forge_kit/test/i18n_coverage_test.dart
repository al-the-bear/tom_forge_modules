// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_kit_en.json, no entry is unused, every element has
// its type suffix and keys, parameters match, and no user-visible literal is
// left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _fontName = "a font's name (a proper name)";
const _id = 'an id, not a text of the screen';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_kit',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeKitText',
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
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // Developer logs and traces.
        r'(^|\.)_?log$',
        r'^ErrorDescription$',
        r'^forgeActionAuthTrailSink$',
        r'(Error|Exception)\.[a-z]\w*$',
      ],
      allowedLiterals: [
        for (final font in const [
          'Menlo',
          'Monaco',
          'SF Mono',
          'Courier New',
          'Consolas',
          'Cascadia Code',
          'JetBrains Mono',
          'Fira Code',
        ])
          AllowedLiteral(
            file: 'lib/src/services/forge_editor_settings.dart',
            text: font,
            reason: _fontName,
          ),
        for (final suffix in const ['Switch', 'Select', 'Button', 'Field'])
          AllowedLiteral(
            file: 'lib/src/actions/forge_element_auth.dart',
            text: suffix,
            reason: 'the type suffix of an authorization id ($_id)',
          ),
        for (final _ in const [0, 1])
          const AllowedLiteral(
            file: 'lib/src/defaults/default_module_registry.dart',
            text: 'Shell',
            reason: "a diagnostic's source, the producer's id ($_id)",
          ),
        const AllowedLiteral(
          file: 'lib/src/model/forge_action_state.dart',
          text: 'ForgeActionState({}, enabled: {}, visible: {})',
          reason: 'toString, for developers',
        ),
      ],
    );
  });
}
