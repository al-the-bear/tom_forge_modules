// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the editor and every
// element of its settings page are declared in
// lib/resources/tom_forge_md_editor_auth.json, and nothing declared is
// unused. Their ids are data (the editor type's id, the description), so
// they are named as used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_md_editor',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: [
        forgeEditorAuthId(forgeMarkdownEditorType().id),
        forgeEditorAuthId(forgeMarkdownFileKind().id),
        ...forgeConfigurationAuthIds(
          ForgeMarkdownEditorConfiguration.description,
        ),
      ],
    );
  });
}
