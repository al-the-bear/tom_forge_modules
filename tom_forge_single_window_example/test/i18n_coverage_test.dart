// The example's own texts and its code agree (the workspace guideline
// i18n.md section 7): every id the code names is in
// lib/resources/tom_forge_single_window_example_en.json, no entry is unused,
// every element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_single_window_example/main.dart'
    show sampleFileContent;
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_single_window_example',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(
          r'\b(textScope|texts)\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [r'^debugPrint$'],
      allowedLiterals: [
        const AllowedLiteral(
          file: 'lib/src/kit_yaml_window.dart',
          text: 'Tom Forge Kit',
          reason: 'the product\'s name (i18n.md section 9)',
        ),
        const AllowedLiteral(
          file: 'lib/src/sample_file.dart',
          // As the scanner reads the multi-line literal: with the line
          // break after its opening quotes, which Dart leaves out.
          text: '\n$sampleFileContent',
          reason: 'the sample file\'s content, a document the user edits',
        ),
        AllowedLiteral(
          file: 'lib/src/sample_file.dart',
          text:
              '{}/Library/Application Support/'
              'tom_forge_single_window_example/{}',
          reason: 'a path on disk',
        ),
      ],
    );
  });
}
