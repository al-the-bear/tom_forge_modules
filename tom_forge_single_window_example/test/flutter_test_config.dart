// `flutter test` runs `testExecutable` before every suite of this package:
// it installs the example's assembled texts (buildkit :tom-resources, from
// the mounts in buildkit.yaml) before every test, as `main` installs them
// before the first widget.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeInstallTexts;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts =
      jsonDecode(
            File(
              'assets/resources/tom_forge_single_window_example_en.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  setUp(() => forgeInstallTexts(texts));
  await testMain();
}
