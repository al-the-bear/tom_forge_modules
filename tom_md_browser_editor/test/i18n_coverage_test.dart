// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_md_browser_editor_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_browser_editor',
      carriers: const [
        TextIdCarrier.call(
          r'\btexts\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // The trail and error reports are for developers.
      nonUserCalls: const [
        r'^mdBrowserTrail$',
        r'^mdBrowserReport$',
        r'^StateError$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/mermaid/mermaid_parser.dart',
          text: 'end note',
          reason: 'mermaid syntax, read from the source',
        ),
        AllowedLiteral(
          file: 'lib/src/mermaid/mermaid_painters.dart',
          text: 'left of',
          reason: 'mermaid syntax (a note\'s placement)',
        ),
        AllowedLiteral(
          file: 'lib/src/mermaid/mermaid_painters.dart',
          text: 'right of',
          reason: 'mermaid syntax (a note\'s placement)',
        ),
        AllowedLiteral(
          file: 'lib/src/model/md_browser_document.dart',
          text: 'Id',
          reason: 'the header of a records table, read from the document',
        ),
        AllowedLiteral(
          file: 'lib/src/model/md_browser_document.dart',
          text: 'MdBrowserHeading({}, h{}, {})',
          reason: 'toString, for developers',
        ),
        AllowedLiteral(
          file: 'lib/src/editing/md_team_review_text.dart',
          text: 'Item removed',
          reason: 'a conflict topic the runtime writes, read from the document',
        ),
        AllowedLiteral(
          file: 'lib/src/editing/md_team_review_text.dart',
          text: 'Item moved',
          reason: 'a conflict topic the runtime writes, read from the document',
        ),
        AllowedLiteral(
          file: 'lib/src/editing/md_team_review_text.dart',
          text: 'Headline changed',
          reason: 'a conflict topic the runtime writes, read from the document',
        ),
        AllowedLiteral(
          file: 'lib/src/editing/md_browser_editing.dart',
          text: 'not made: {}',
          reason: 'toString, for developers',
        ),
        AllowedLiteral(
          file: 'lib/src/model/md_browser_target.dart',
          text: 'MdBrowserTarget({}, line {}',
          reason: 'toString, for developers',
        ),
      ],
    );
  });
}
