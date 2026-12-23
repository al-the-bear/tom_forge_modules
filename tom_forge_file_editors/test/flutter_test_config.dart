// `flutter test` runs `testExecutable` before every suite of this package:
// it registers Forge's desktop components — the terminal, the Dart adapter's
// editor type, the keychain and the desktop host — for every shell the
// suites make, as an application does at start, composed from the shell
// parts themselves. Without it a shell has only the shell core's (no
// terminals, files opened as plain text). The Markdown and YAML adapters are
// not this package's: its suites register file kinds of their own.

import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:tom_forge_kit/tom_forge_kit.dart'
    show forgeInScope, forgeInstallTexts;
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_desktop_host/tom_forge_desktop_host.dart';
import 'package:tom_forge_platform_secrets/tom_forge_platform_secrets.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart' show ForgeShellComponents;
import 'package:tom_forge_terminal/tom_forge_terminal.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  ForgeShellComponents.register(
    forgeInScope('tom_forge_terminal', forgeTerminalComponents)
        .mergedWith(
          ForgeShellComponents(
            editorTypes: [
              forgeInScope('tom_forge_dart_editor', forgeDartEditorType),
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
  // This package's texts, the plain-text editor's and the Dart editor
  // adapter's, each under its package's name, where the suites make the
  // module, its text editors and the editor type above.
  final adapterTexts = <String, dynamic>{
    for (final package in const [
      'tom_forge_file_editors',
      'tom_forge_plain_text_editor',
      'tom_forge_dart_editor',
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
  // The components the editors construct, each under its package's name at
  // the root: tom_file_editors' text and `.env` editors, tom_todo_ui's
  // todo-file editor, and the Dart editor below its adapter.
  Map<String, dynamic> moduleTexts(String package, String root) =>
      (jsonDecode(
                File(
                  '$root/$package/lib/resources/${package}_en.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>)[package]
          as Map<String, dynamic>;
  setUp(
    () => forgeInstallTexts({
      ...shellTexts,
      'shell': shellTexts,
      ...adapterTexts,
      'tom_file_editors': moduleTexts('tom_file_editors', '../../modules'),
      'tom_todo_ui': moduleTexts('tom_todo_ui', '../../modules'),
      'tom_forge_dart_editor': {
        ...adapterTexts['tom_forge_dart_editor'] as Map<String, dynamic>,
        'tom_dart_editor': moduleTexts('tom_dart_editor', '..'),
      },
    }),
  );
  await testMain();
}
