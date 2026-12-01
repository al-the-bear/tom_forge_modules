// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8). The core is pure Dart
// and shows nothing, so it has no element to declare; its authorization
// file is empty, and this test keeps it so.
import 'package:test/test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage('tom_website_editor_core');
  });
}
