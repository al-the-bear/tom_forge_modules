// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The plain-text editor
// has no element of its own to declare: the editor is graded by whoever
// offers it (the panel shell as `editors.plaintextEditor`, the file module
// as `editors.textEditor`), and its view is tom_file_editors' text editor.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_plain_text_editor',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
    );
  });
}
