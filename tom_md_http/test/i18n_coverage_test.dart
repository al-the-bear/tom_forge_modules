// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_md_http_en.json, no entry is unused, every element has
// its type suffix and keys, parameters match, and no user-visible literal is
// left in lib/. The provider resolves nothing: a failed save carries a
// ForgeText the host resolves under the package's scope.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_http',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // The Markdown editor's log (i18n.md section 9: log lines).
        r'^MdEditorDebug\.logger\.',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/http_document_provider.dart',
          text: 'text/markdown; charset=utf-8',
          reason: 'the Content-Type header of the PUT: a protocol value',
        ),
      ],
    );
  });
}
