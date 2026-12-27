// `flutter test` runs `testExecutable` before every suite of this package:
// it registers Forge's desktop components — the terminal, the code editors
// (Markdown, Dart, YAML), the keychain — for every shell the suites make, as
// an application does at start. Without it a shell has only the shell core's
// (no terminals, files opened as plain text).
//
// It also installs Forge's texts before each test, and the board's and
// the checklist's, the calendar's, the editor's and the grid's (tom_board_ui,
// tom_todo_ui, tom_calendar_ui, tom_rich_text_editor, tom_sheet_ui, tom_storage_ui,
// tom_credentials_ui, tom_sync_ui, tom_host_ui and tom_ai_trail_ui, Forge's
// office and PDF editors', with the
// Webwork bindings' own, the pure-Dart Webwork packages' whose
// references the history, notices and markers carry, the shell's and this
// package's own) under their package names,
// where Webwork constructs them, as the workspace guideline
// i18n.md asks: a Forge component reads its labels from the text resources,
// and without them it shows text ids (the menu bar then no longer fits the
// window). They are tom_forge_ui's assembled texts (buildkit :tom-resources),
// read from that package, with the shell's and the views' also at the root
// scope, as tom_forge_ui's own suite installs them.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart'
    show forgeInstallTexts, useForgeDesktopComponents;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useForgeDesktopComponents();
  final assembled =
      jsonDecode(
            File.fromUri(
              _packageRoot(
                'tom_forge_ui',
              ).resolve('assets/resources/tom_forge_ui_en.json'),
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final atRoot =
      const [
            'search',
            'outline',
            'revisions',
            'quickOpen',
            'commandPalette',
            'shell',
          ]
          .map((scope) => assembled[scope] as Map<String, dynamic>)
          .fold(<String, dynamic>{}, _merged);
  setUp(
    () => forgeInstallTexts(
      _merged(
        _merged(atRoot, assembled),
        _merged(
          _moduleTexts('tom_board_ui'),
          _merged(
            _merged(
              _moduleTexts('tom_todo_ui'),
              _moduleTexts('tom_calendar_ui'),
            ),
            _merged(
              _merged(
                _moduleTexts('tom_rich_text_editor'),
                _moduleTexts('tom_webwork_documents'),
              ),
              _merged(
                _moduleTexts('tom_sheet_ui'),
                _merged(
                  _moduleTexts('tom_webwork_spreadsheets'),
                  _merged(
                    _merged(
                      _merged(
                        _moduleTexts('tom_storage_ui'),
                        _moduleTexts('tom_annotations_ui'),
                      ),
                      _merged(
                        _merged(
                          _moduleTexts('tom_credentials_ui'),
                          _moduleTexts('tom_sync_ui'),
                        ),
                        _merged(
                          _moduleTexts('tom_host_ui'),
                          _moduleTexts('tom_ai_trail_ui'),
                        ),
                      ),
                    ),
                    _merged(_merged(_webworkTexts, _ownTexts), _officeTexts),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await testMain();
}

/// This package's texts and the shell's (`tom_webwork_ui`): under their
/// package names, where Webforge mounts them, and this package's also at the
/// root, for a test that constructs the module outside its scope (its
/// `textScope` is then the root).
Map<String, dynamic> get _ownTexts {
  final own = _moduleTexts('tom_webwork_forge');
  return _merged(
    _merged(own['tom_webwork_forge'] as Map<String, dynamic>, own),
    _moduleTexts('tom_webwork_ui'),
  );
}

/// Forge's office and PDF editors' texts (07_woneb15: a file section opens
/// in them), each under its package name, where Webforge mounts them.
Map<String, dynamic> get _officeTexts => const [
  'tom_forge_office_lok',
  'tom_office_editor',
  'tom_forge_pdf_pdfium',
  'tom_pdf_editor',
].map(_moduleTexts).fold(<String, dynamic>{}, _merged);

/// The pure-Dart Webwork packages' texts, each under its package name at the
/// root, where every root mounts them: the references a history label, a
/// notice or a marker carries resolve there.
Map<String, dynamic> get _webworkTexts => const [
  'tom_webwork_core',
  'tom_webwork_export',
  'tom_webwork_structure',
  'tom_webwork_scripts',
].map(_moduleTexts).fold(<String, dynamic>{}, _merged);

/// A module's texts (tom_board_ui, tom_todo_ui, …), under the scope Webwork
/// constructs its components in, its package name.
Map<String, dynamic> _moduleTexts(String module) =>
    jsonDecode(
          File.fromUri(
            _packageRoot(module).resolve('lib/resources/${module}_en.json'),
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

/// The root folder of [package], as this package resolved it
/// (`.dart_tool/package_config.json`; `flutter test` runs in the package
/// folder, and `Isolate.resolvePackageUri` is not available there).
Uri _packageRoot(String package) {
  final configFile = File('.dart_tool/package_config.json');
  final config = jsonDecode(configFile.readAsStringSync()) as Map;
  final entry = (config['packages'] as List).cast<Map>().firstWhere(
    (p) => p['name'] == package,
  );
  final root = configFile.absolute.uri.resolve(entry['rootUri'] as String);
  return root.path.endsWith('/') ? root : Uri.parse('$root/');
}

/// [b] laid over [a], section by section.
Map<String, dynamic> _merged(Map<String, dynamic> a, Map<String, dynamic> b) =>
    {
      ...a,
      for (final MapEntry(:key, :value) in b.entries)
        key: value is Map<String, dynamic> && a[key] is Map<String, dynamic>
            ? _merged(a[key] as Map<String, dynamic>, value)
            : value,
    };
