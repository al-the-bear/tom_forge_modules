/// Every protectable element of `tom_yaml_editor` is declared in
/// `lib/resources/tom_yaml_editor_auth.json`, and every declaration is used
/// (the workspace guideline `ui_authorization.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_yaml_editor',
      carriers: const [
        TextIdCarrier.call(r'\b_?texts\.auth'),
        TextIdCarrier.call(r'\b_?texts\.(text|word)', includesKey: true),
        TextIdCarrier.call(
          r'YamlEditorTexts\.of\(\s*context,?\s*\)\.text',
          includesKey: true,
        ),
      ],
    );
  });
}
