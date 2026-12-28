/// The compiled form of the `## Example` section in `../README.md`.
///
/// The `dart` fence in that section appears here verbatim, and
/// `tom_webwork_core`'s `wonecodeprpb4_package_readme_test.dart` fails if it
/// stops doing so — a snippet that is only displayed has not been shown to
/// compile.
library;

import 'package:tom_webwork_script_editor/tom_webwork_script_editor.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A root opens the editor once at start-up, over its own generated summary
/// scopes, and supplies it to the shell; without it every `script` section
/// keeps the plain editor.
Future<void> supplyScriptEditor(
  WebworkAppState app,
  Future<void> Function() initializeScopes,
) async {
  final opening = await openWebworkDartScriptEditor(
    initializeScopes: initializeScopes,
  );
  app.scriptSourceEditor = opening.editor;
}
