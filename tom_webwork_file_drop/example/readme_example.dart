/// The compiled form of the `## Example` section in `../README.md`.
///
/// The `dart` fence in that section appears here verbatim, and
/// `tom_webwork_core`'s `wonecodeprpb4_package_readme_test.dart` fails if it
/// stops doing so — a snippet that is only displayed has not been shown to
/// compile.
library;

import 'package:tom_webwork_file_drop/tom_webwork_file_drop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A composition root gives the shell its drop target once, after building
/// the app state; every section tab then takes dropped files.
void bindFileDrop(WebworkAppState app) {
  app.fileDrop = webworkFileDrop;
}
