// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the editors of the
// module's own kinds are declared in
// lib/resources/tom_forge_file_editors_auth.json, and nothing declared is
// unused. Their ids are data (the kinds' names), so they are named as used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_file_editors/tom_forge_file_editors.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeEditorAuthId;
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_file_editors',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: [
        for (final kind in ForgeFileKind.values) forgeEditorAuthId(kind.name),
      ],
    );
  });
}
