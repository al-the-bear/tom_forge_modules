// `flutter test` runs `testExecutable` before every suite of this package.
//
// The explorer has no texts of its own yet (a view of the Webwork rework),
// but it shows the kit's: the Open With entries and the decorations' tooltips
// are tom_forge_kit's. The kit's libraries are installed before each test,
// each mounted at the root under its package name, as every application
// mounts them (the workspace guideline i18n.md section 4.5).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeInstallTexts;

const _libraries = [
  'tom_forge_core',
  'tom_forge_kit',
  'tom_forge_shared_ui',
  'tom_editors_shared',
];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = <String, dynamic>{
    for (final library in _libraries)
      ...jsonDecode(
            File(
              '../$library/lib/resources/${library}_en.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>,
  };
  setUp(() => forgeInstallTexts(texts));
  await testMain();
}
