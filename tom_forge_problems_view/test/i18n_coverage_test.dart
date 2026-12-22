import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_problems_view',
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
          file: 'lib/src/forge_problems_view_module.dart',
          text: 'Problems',
          reason:
              'the placement group\'s key, which joins views into one tab '
              '(its title is groupTitle)',
        ),
        AllowedLiteral(
          file: 'lib/src/forge_problems_view.dart',
          text: 'Aa',
          reason:
              'the match-case toggle\'s glyph, drawn like an icon '
              '(its words are the tooltip)',
        ),
      ],
    );
  });
}
