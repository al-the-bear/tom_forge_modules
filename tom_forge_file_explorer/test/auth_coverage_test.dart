// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element its code names is declared in
// lib/resources/tom_forge_file_explorer_auth.json, and nothing declared is
// unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_file_explorer/tom_forge_file_explorer.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeViewAuthId;
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_file_explorer',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]exts?\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.call(r'_menuItem'),
        TextIdCarrier.call(r'_hiddenCountButton'),
        TextIdCarrier.call(r'_hiddenToggleButton'),
        TextIdCarrier.namedArgument('dialogId'),
        TextIdCarrier.namedArgument('fieldId'),
        TextIdCarrier.namedArgument('confirmId'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: [forgeViewAuthId(forgeExplorerViewId)],
    );
  });
}
