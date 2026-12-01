// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_website_editor_core_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/. The core resolves nothing: its
// messages are WebsiteCoreText references the editor resolves.
import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_website_editor_core',
      carriers: const [
        TextIdCarrier.call(
          r'\bWebsiteCoreText',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        // A programming error of the caller (an id the registry does not
        // hold), never shown to the user.
        r'^ArgumentError\.value$',
        // The JSON Schema of tom.website-editor.yaml: the file format's
        // documentation, written into the generated schema file.
        r'^(String|Int|List|Map|Object|Any)Spec$',
      ],
    );
  });
}
