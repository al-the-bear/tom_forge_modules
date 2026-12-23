/// Every user-visible text of `tom_md_editor` is an entry of
/// `lib/resources/tom_md_editor_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _font = 'a font family the theme asks for, a name, not a word';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_editor',
      carriers: const [
        // The editor's texts (MdEditorTexts.of, a holder's, a cached copy).
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Read where no local `texts` is at hand.
        TextIdCarrier.call(
          r'MdEditorTexts\.of\(\s*context,?\s*\)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // The actions' titles, read under the given texts or the scope the
        // factory is called in.
        TextIdCarrier.call(
          r'\(texts \?\? TomTexts\(TomScope\.current\)\)\.word',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Refusals and link errors: text references resolved where shown.
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // Debug logs and descriptions: never shown to a user.
      nonUserCalls: const [
        r'^MdEditorDebug\.logger\.',
        r'^ErrorDescription$',
        r'^debugPrint$',
        r'^trailEvent$',
        r'^_log$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/theme/md_editor_theme.dart',
          text: 'Segoe UI',
          reason: _font,
        ),
        AllowedLiteral(
          file: 'lib/src/theme/md_editor_theme.dart',
          text: 'Georgia',
          reason: _font,
        ),
        AllowedLiteral(
          file: 'lib/src/theme/md_editor_theme.dart',
          text: 'Cascadia Code',
          reason: _font,
        ),
        AllowedLiteral(
          file: 'lib/src/integration/md_standalone_integration.dart',
          text: 'Segoe UI',
          reason: _font,
        ),
        AllowedLiteral(
          file: 'lib/src/integration/md_standalone_integration.dart',
          text: 'Cascadia Code',
          reason: _font,
        ),
        AllowedLiteral(
          file: 'lib/src/models/md_section.dart',
          text: 'MdSection(level={}, headline={})',
          reason: 'a debug description (toString), never shown to a user',
        ),
        AllowedLiteral(
          file: 'lib/src/plugins/md_code_plugin.dart',
          text: '```\n// code here\n```',
          reason: 'Markdown the plugin inserts into the document, not a word',
        ),
      ],
    );
  });
}
