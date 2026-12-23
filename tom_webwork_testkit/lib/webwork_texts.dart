/// Text references resolved in a test, as a root resolves them.
///
/// A pure-Dart Webwork package hands its sentences out as text references
/// (`WebworkCoreText`, `WebworkExportText`, ...), whose keys carry the
/// package; a root mounts each package under its name and the shell's
/// `webworkResolveText` reads them from the root scope. A test that asserts
/// what a refusal or a marker says installs the packages' files the same way
/// ([installWebworkTexts]) and reads the reference with [webworkTestText].
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_core_kernel/tom_core_kernel.dart' show TomScope, TomTexts;
import 'package:tom_forge_core/tom_forge_text.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// Installs the English files of [packages], each mounted under its name at
/// the top level, as every Webwork root mounts them. [repositoryRoot] holds
/// the packages' folders (default: the parent of the package under test); a
/// package outside it (`tom_calendar_model`) is found through the
/// package configuration of the package under test.
void installWebworkTexts(
  List<String> packages, {
  String repositoryRoot = '..',
}) => installTexts(
  mergeTexts([
    for (final package in packages)
      PackageTexts.load(
        package,
        packageRoot: _packageRoot(package, repositoryRoot),
      ).mountedAt(),
  ]),
);

/// [package]'s folder: beside the package under test in [repositoryRoot],
/// else where the package configuration of the current directory (the
/// package under test) resolves it.
String _packageRoot(String package, String repositoryRoot) {
  final sibling = p.join(repositoryRoot, package);
  if (Directory(sibling).existsSync()) return sibling;
  final config = File(p.join('.dart_tool', 'package_config.json'));
  final packages =
      (jsonDecode(config.readAsStringSync())
              as Map<String, Object?>)['packages']
          as List<Object?>;
  for (final entry in packages.cast<Map<String, Object?>>()) {
    if (entry['name'] != package) continue;
    final root = Uri.parse(entry['rootUri']! as String);
    return root.isAbsolute
        ? p.fromUri(root)
        : p.normalize(p.join('.dart_tool', p.fromUri(root)));
  }
  throw StateError(
    '$package is neither beside the package under test nor '
    'in its package configuration',
  );
}

/// [text] in the installed English: a reference resolved with its
/// parameters (a reference among them, or in a list, first); a string as it
/// is.
String webworkTestText(Object? text) {
  if (text is! ForgeText) return '$text';
  if (text.isLiteral) return text.fallback ?? '';
  final fallback = text.fallback;
  if (fallback != null) return text.fill(fallback);
  return TomTexts(TomScope.defaultScope).text(
    text.key,
    params: {
      for (final entry in text.params.entries) entry.key: _value(entry.value),
    },
  );
}

Object? _value(Object? value) => switch (value) {
  final ForgeText text => webworkTestText(text),
  final List<Object?> list => [for (final item in list) _value(item)],
  _ => value,
};
