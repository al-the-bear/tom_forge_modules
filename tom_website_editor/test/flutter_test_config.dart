// `flutter test` runs `testExecutable` before every suite of this package:
// it registers Forge's desktop components — the terminal, the editor types
// of the Markdown, Dart and YAML adapters, the keychain and the desktop
// host — for every shell the suites make, as an application does at start,
// composed from the shell parts themselves (what the umbrella's
// `forgeDesktopComponents` is). Without it a shell has only the shell core's
// (no terminals, files opened as plain text).

import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:tom_forge_kit/tom_forge_kit.dart'
    show forgeInScope, forgeInstallTexts;
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_desktop_host/tom_forge_desktop_host.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_forge_platform_secrets/tom_forge_platform_secrets.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart' show ForgeShellComponents;
import 'package:tom_forge_terminal/tom_forge_terminal.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  ForgeShellComponents.register(
    forgeInScope('tom_forge_terminal', forgeTerminalComponents)
        .mergedWith(
          ForgeShellComponents(
            editorTypes: [
              forgeInScope('tom_forge_md_editor', forgeMarkdownEditorType),
              forgeInScope('tom_forge_dart_editor', forgeDartEditorType),
              forgeInScope('tom_forge_yaml_editor', forgeYamlEditorType),
            ],
          ),
        )
        .mergedWith(forgePlatformSecretComponents)
        .mergedWith(forgeDesktopHostComponents),
  );
  // The panel shell's texts, which every suite that shows the shell needs:
  // installed before every test at the root scope (a shell module
  // constructed as it is) and under `shell` (one mounted as an application
  // mounts it).
  final shellTexts =
      (jsonDecode(
                File(
                  '../tom_forge_shell/lib/resources/tom_forge_shell_en.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>)['tom_forge_shell']
          as Map<String, dynamic>;
  // The code editor adapters' and the plain-text editor's texts, under the
  // names of their packages, where the editor types above and the shell's
  // text editors are made.
  final adapterTexts = <String, dynamic>{
    for (final package in const [
      'tom_forge_md_editor',
      'tom_forge_dart_editor',
      'tom_forge_yaml_editor',
      'tom_forge_plain_text_editor',
      'tom_forge_terminal',
      'tom_terminal_view',
    ])
      ...jsonDecode(
            File(
              '../$package/lib/resources/${package}_en.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>,
  };
  // The website editor's own texts with its core's below them, as an
  // application mounts them: at the root (a component constructed as it is
  // in a suite) and under `tom_website_editor` (one constructed in its
  // package's scope).
  Map<String, dynamic> block(String file, String package) =>
      (jsonDecode(File(file).readAsStringSync())
              as Map<String, dynamic>)[package]
          as Map<String, dynamic>;
  final editorTexts = {
    ...block('lib/resources/tom_website_editor_en.json', 'tom_website_editor'),
    'tom_website_editor_core': block(
      '../tom_website_editor_core/lib/resources/tom_website_editor_core_en.json',
      'tom_website_editor_core',
    ),
  };
  setUp(
    () => forgeInstallTexts({
      ...shellTexts,
      'shell': shellTexts,
      ...adapterTexts,
      ...editorTexts,
      'tom_website_editor': editorTexts,
    }),
  );
  await testMain();
}
