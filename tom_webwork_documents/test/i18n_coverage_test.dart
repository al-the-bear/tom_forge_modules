// The package's texts and its code agree (the workspace guideline i18n.md
// section 7) for the code that reads its texts from
// lib/resources/tom_webwork_documents_en.json: the editor over a section and
// its embed plugin. Every id the code names is in the file, no entry is
// unused, every element has its type suffix and keys, parameters match, and
// no user-visible literal is left in those files.
//
// The read-only text body still words its placeholders in code; the webwork
// quest's Webwork text migration moves them, and then this test checks the
// whole package with expectTextCoverage.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

/// The code that reads its texts from the resource file.
bool migrated(String file) =>
    file == 'lib/src/document_editor.dart' ||
    file == 'lib/src/embed_block.dart' ||
    file == 'lib/src/blocks_codec.dart' ||
    file.startsWith('lib/resources/');

void main() {
  test('texts and code agree', () {
    final report = checkWebworkTextCoverage(
      'tom_webwork_documents',
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/blocks_codec.dart',
          text: 'Edit document',
          reason:
              'an undo-history label, worded in code as every D2 mutation '
              'label of the document model is; they move to text references '
              'together with core\'s texts (webwork 05d_woneb3)',
        ),
      ],
    );
    final findings = [
      for (final finding in report.findings)
        if (migrated(finding.file)) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
