// Tolerant golden comparator — absorbs sub-pixel font / anti-aliasing drift
// that differs across hosts and Flutter engine revisions, so pixel goldens do
// not oscillate red when the same suite runs on a different machine.
//
// Why: Flutter's default `LocalFileComparator` is exact-match. The shell
// screenshots render themed text and icons; font hinting and anti-aliasing
// produce tiny per-pixel differences between the host/engine that generated the
// goldens and any other host/engine — the same font/AA drift that RCJ16 saw on
// the sibling Flutter suites after the Flutter 3.44.6 SDK bump. A percentage
// threshold lets that sub-pixel noise pass while genuine visual regressions
// (layout shifts, colour/theme changes) still fail, because those move far more
// than the threshold's worth of pixels.
//
// `flutter test` auto-discovers this file (walking up from the test file to the
// package root) and runs `testExecutable` before the suite, installing the
// comparator. See quest todo RCJ17.
//
// It also registers Forge's desktop components (the terminal, the code
// editors, the keychain) for every shell the suites make, as an application
// does at start (useForgeDesktopComponents).

import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:tom_forge_shell/tom_forge_shell.dart' show forgeInstallTexts;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart' show useForgeDesktopComponents;

/// Fraction (0.0–1.0) of pixel difference tolerated before a golden fails.
/// 3% comfortably absorbs the observed <1.5% cross-host font/AA drift with
/// margin, while staying well below the double-digit deltas a real layout or
/// theme regression produces.
const double _goldenTolerance = 0.03;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useForgeDesktopComponents();
  final defaultComparator = goldenFileComparator as LocalFileComparator;
  goldenFileComparator = _TolerantGoldenComparator(
    // Append a filename so LocalFileComparator's internal dirname() recovers the
    // exact original basedir (the running test file's directory).
    Uri.parse('${defaultComparator.basedir}flutter_test_config.dart'),
    tolerance: _goldenTolerance,
  );
  // The umbrella's assembled texts (buildkit :tom-resources, from the mounts
  // in buildkit.yaml): every package under the scope forgeDesktopComponents
  // and forgeDesktopViewModules construct it in. The shell's and the views'
  // are also installed at the root scope, for a suite that constructs a
  // module as it is (merged section by section; the shell's last, so its
  // texts win where two packages name the same element, each package's
  // `module.nameText`).
  final assembled =
      jsonDecode(
            File('assets/resources/tom_forge_ui_en.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final atRoot =
      const [
            'explorer',
            'problems',
            'search',
            'outline',
            'output',
            'revisions',
            'quickOpen',
            'commandPalette',
            'shell',
          ]
          .map((scope) => assembled[scope] as Map<String, dynamic>)
          .fold(<String, dynamic>{}, _merged);
  // The YAML, Markdown and Dart editors, mounted below their adapters, also
  // where a suite that builds an adapter as it is constructs them:
  // `tom_yaml_editor`, `tom_md_editor` (with its plugins) and
  // `tom_dart_editor` at the root.
  final yamlEditor = {
    'tom_yaml_editor':
        (assembled['tom_forge_yaml_editor']
            as Map<String, dynamic>)['tom_yaml_editor'],
    'tom_md_editor':
        (assembled['tom_forge_md_editor']
            as Map<String, dynamic>)['tom_md_editor'],
    'tom_dart_editor':
        (assembled['tom_forge_dart_editor']
            as Map<String, dynamic>)['tom_dart_editor'],
  };
  setUp(
    () => forgeInstallTexts(_merged(_merged(atRoot, yamlEditor), assembled)),
  );
  await testMain();
}

/// [LocalFileComparator] that passes when the pixel difference is within
/// [tolerance]; otherwise it fails exactly like the default comparator
/// (writing the failure PNGs and throwing).
class _TolerantGoldenComparator extends LocalFileComparator {
  _TolerantGoldenComparator(super.testFile, {required this.tolerance});

  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) {
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    throw FlutterError(error);
  }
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
