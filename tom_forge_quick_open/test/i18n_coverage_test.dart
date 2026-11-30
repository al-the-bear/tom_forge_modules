// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in lib/resources/tom_forge_quick_open_en.json,
// no entry is unused, every element has its type suffix and keys,
// parameters match, and no user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_quick_open',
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
      nonUserCalls: const [r'^ForgeText\.literal$', r'^ErrorDescription$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/forge_quick_open.dart',
          text: 'Ctrl',
          reason: 'a key\'s name as the platform writes it in a shortcut',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_quick_open.dart',
          text: 'Alt',
          reason: 'a key\'s name as the platform writes it in a shortcut',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_quick_open.dart',
          text: 'Shift',
          reason: 'a key\'s name as the platform writes it in a shortcut',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_quick_open.dart',
          text: 'Aa',
          reason:
              'the match-case toggle\'s glyph, drawn like an icon '
              '(its words are the tooltip)',
        ),
      ],
    );
  });
}
