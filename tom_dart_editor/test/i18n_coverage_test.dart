/// Every user-visible text of `tom_dart_editor` is an entry of
/// `lib/resources/tom_dart_editor_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`). Analyzer messages are shown as they come.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _monospace =
    'a monospace font family the editor asks for, a name, not a word';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_dart_editor',
      carriers: const [
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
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
          file: 'lib/src/dart_light_highlighter.dart',
          text: 'Function',
          reason: 'a Dart keyword the highlighter matches, not a word',
        ),
        AllowedLiteral(
          file: 'lib/src/dart_standalone_integration.dart',
          text: 'JetBrains Mono',
          reason: _monospace,
        ),
        AllowedLiteral(
          file: 'lib/src/highlight_types.dart',
          text: 'JetBrains Mono, Menlo, Monaco, monospace',
          reason: _monospace,
        ),
      ],
    );
  });
}
