/// Every user-visible text of `tom_md_mermaid` is an entry of
/// `lib/resources/tom_md_mermaid_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`). The plugin reads its words under its
/// own package's scope below the editor's (`MdEditorTexts.forPackage`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _syntax = 'Markdown the plugin inserts into the document, not a word';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_mermaid',
      carriers: const [
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // Debug logs: never shown to a user.
      nonUserCalls: const [r'^MdEditorDebug\.logger\.'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/md_mermaid_plugin.dart',
          text: '```mermaid\ngraph TD\n  A[Start] --> B[End]\n```',
          reason: _syntax,
        ),
      ],
    );
  });
}
