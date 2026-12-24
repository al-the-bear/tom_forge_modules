// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_file_explorer_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// Why a rule name of the rules text is no text: it is the syntax the user
/// writes and the parser reads (`forgeExplorerParseRules`), the same in
/// every language, as `ForgeFilterRule.describe` writes it.
const _ruleSyntax =
    'a rule name of the rules text\'s syntax, read by the parser, not shown';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_file_explorer',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'[tT]exts?\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The explorer's own context-menu entries, the footer's hidden
        // count and the hidden list's show / hide button.
        TextIdCarrier.call(r'_menuItem'),
        TextIdCarrier.call(
          r'[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(r'_hiddenCountButton', implicitParams: {'count'}),
        TextIdCarrier.call(r'_hiddenToggleButton'),
        // The ids of a name prompt: its dialog, field and confirm button.
        TextIdCarrier.namedArgument('dialogId'),
        TextIdCarrier.namedArgument('fieldId'),
        TextIdCarrier.namedArgument('confirmId'),
      ],
      nonUserCalls: const [r'^ForgeText\.literal$', r'^ErrorDescription$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'include extensions',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'exclude extensions',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'hidden entries',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'gitignored entries',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'todo siblings',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_explorer_settings.dart',
          text: 'archived and deleted todo files',
          reason: _ruleSyntax,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_file_explorer_module.dart',
          text: 'Explorer',
          reason:
              'the placement group\'s key, which joins views into one tab '
              '(its title is groupTitle)',
        ),
      ],
    );
  });
}
