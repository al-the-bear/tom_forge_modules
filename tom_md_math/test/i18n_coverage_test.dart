/// Every user-visible text of `tom_md_math` is an entry of
/// `lib/resources/tom_md_math_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`). The plugin reads its words under its
/// own package's scope below the editor's (`MdEditorTexts.forPackage`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_math',
      carriers: const [
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // Debug logs: never shown to a user.
      nonUserCalls: const [r'^MdEditorDebug\.logger\.'],
    );
  });
}
