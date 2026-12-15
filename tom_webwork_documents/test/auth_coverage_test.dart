// The package's authorization declarations and its code agree (the workspace
// guideline ui_authorization.md section 8). The package names no interactive
// element of its own — the editor's grades and the "/" menu are
// tom_rich_text_editor's, the embed frame's tom_webwork_ui's — so it carries
// no authorization file, and this test holds that.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage('tom_webwork_documents');
  });
}
