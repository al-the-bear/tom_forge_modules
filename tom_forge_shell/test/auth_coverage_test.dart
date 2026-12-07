// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): every interactive
// element its code names — a tomId, an action's title, an authId, a part
// graded in place — is declared in
// lib/resources/tom_forge_shell_auth.json, and nothing declared is unused.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The shell's own elements whose ids are built from data: its plain text
/// editor and the tiles and settings of its configuration descriptions.
/// (The editor types and external tools an application registers are the
/// application's data, graded under the shell's scope and named by its
/// policy; the shell cannot declare them.)
List<String> shellDataElementIds() => [
  forgeEditorAuthId(DefaultLayoutController.plainTextTypeId),
  ...forgeConfigurationAuthIds(ForgeShellConfiguration.description),
  ...forgeConfigurationAuthIds(ForgeShortcutConfiguration.description),
  ...forgeConfigurationAuthIds(ForgeFileTypesConfiguration.description),
  ...forgeConfigurationAuthIds(
    ForgeExternalToolsConfiguration.description(const []),
  ),
];

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_shell',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        // Without a word boundary, as in i18n_coverage_test.dart: the
        // scaffold's resolver is `_shellTextScope`.
        TextIdCarrier.call(r'[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
      ],
      usedIds: shellDataElementIds(),
    );
  });
}
