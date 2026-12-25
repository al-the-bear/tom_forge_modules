// `flutter test` runs `testExecutable` before every suite of this package.
//
// Every test runs on the explorer's own texts
// (lib/resources/tom_forge_file_explorer_en.json), as the workspace guideline
// i18n.md section 7 asks: installed before each test under the package's
// name, the scope the package's tests construct the explorer in. The
// explorer also shows the kit's texts (the Open With entries, the
// decorations' tooltips are tom_forge_kit's): the kit's libraries are
// installed beside them, each mounted at the root under its package name, as
// every application mounts them (the workspace guideline i18n.md section
// 4.5), and so is tom_file_session (the built-in presets' names). A test that installs texts of its own replaces them for itself.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _libraries = [
  'tom_forge_core',
  'tom_forge_kit',
  'tom_forge_shared_ui',
  'tom_editors_shared',
];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = mergeTexts([
    PackageTexts.load('tom_forge_file_explorer').mountedAt(),
    // The built-in filter presets' names (tom_file_session, a library of
    // tom_modules), mounted at the root like the kit's.
    PackageTexts.load(
      'tom_file_session',
      packageRoot: '../../modules/tom_file_session',
    ).mountedAt(),
    for (final library in _libraries)
      jsonDecode(
            File(
              '../$library/lib/resources/${library}_en.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>,
  ]);
  setUp(() => installTexts(texts));
  tearDown(clearTexts);
  await testMain();
}
