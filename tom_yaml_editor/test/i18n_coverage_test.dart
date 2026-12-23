/// Every user-visible text of `tom_yaml_editor` is an entry of
/// `lib/resources/tom_yaml_editor_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _monospace =
    'a monospace font family the source view asks for, a name, not a word';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_yaml_editor',
      carriers: const [
        // The editor's texts (YamlEditorTexts.of, a holder's texts).
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Read where no local `texts` is at hand.
        TextIdCarrier.call(
          r'YamlEditorTexts\.of\(\s*context,?\s*\)\.text',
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
      ],
      // Debug trail lines, error contexts and logs: never shown to a user.
      nonUserCalls: const [
        r'^trailEvent$',
        r'^ErrorDescription$',
        r'^debugPrint$',
        r'^_log$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/text_editor/yaml_source_view.dart',
          text: 'JetBrains Mono',
          reason: _monospace,
        ),
        AllowedLiteral(
          file: 'lib/src/text_editor/yaml_source_view.dart',
          text: 'Menlo',
          reason: _monospace,
        ),
        AllowedLiteral(
          file: 'lib/src/text_editor/yaml_source_view.dart',
          text: 'Monaco',
          reason: _monospace,
        ),
        AllowedLiteral(
          file: 'lib/src/text_editor/yaml_source_view.dart',
          text: 'Courier New',
          reason: _monospace,
        ),
        AllowedLiteral(
          file: 'lib/src/yaml_editor_theme.dart',
          text: '.SF Mono',
          reason: _monospace,
        ),
      ],
    );
  });
}
