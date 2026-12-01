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
  // The application's assembled texts (buildkit :tom-resources), installed
  // before every test as `main` installs them before the first widget. A
  // suite that constructs the shell's module itself, outside the scope the
  // application mounts it under, reads the shell's texts at the root too.
  final texts =
      jsonDecode(
            File(
              'assets/resources/tom_specs_editor_en.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  setUp(
    () => forgeInstallTexts({
      ...texts['shell'] as Map<String, dynamic>,
      ...texts,
    }),
  );
  await testMain();
}
