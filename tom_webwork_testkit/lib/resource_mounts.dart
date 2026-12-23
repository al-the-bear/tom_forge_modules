/// A composition root's `tom-resources:` mounts against the packages it
/// resolves (the workspace guideline `i18n.md` § 8,
/// `app_webwork/_agent_guidelines/i18n.md` § Scopes): every package in the
/// root's graph that has a resource file is mounted — a Flutter package for
/// its widgets, a pure-Dart one for the text references it hands out — and
/// the root's list of packages not mounted yet is exactly the Flutter
/// packages without a file (a pure-Dart package without one shows nothing).
///
/// The list keeps itself honest in both directions: a package that gets its
/// file fails the root's suite until the root mounts it, and a package listed
/// that has one fails until it is taken off the list.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// What [webworkResourceMounts] found in a root.
class WebworkResourceMounts {
  const WebworkResourceMounts({
    required this.mounted,
    required this.withFile,
    required this.withoutFile,
  });

  /// The packages the root's `buildkit.yaml` mounts.
  final Set<String> mounted;

  /// The packages of the root's graph with `lib/resources/<name>_en.json`,
  /// the root included.
  final Set<String> withFile;

  /// The Flutter packages of the root's graph without one.
  final Set<String> withoutFile;

  /// Every disagreement with [notYetMounted] (package → the todo that gives
  /// it a file, or why it has none), one line each; empty when the mounts
  /// hold.
  List<String> findings(Map<String, String> notYetMounted) => [
    for (final name in withFile.difference(mounted).toList()..sort())
      '$name has a resource file and is not mounted in buildkit.yaml',
    for (final name in mounted.difference(withFile).toList()..sort())
      '$name is mounted but is no package of the graph with a resource file',
    for (final name
        in withoutFile.difference(notYetMounted.keys.toSet()).toList()..sort())
      '$name has no resource file and is not on the not-yet-mounted list',
    for (final name
        in notYetMounted.keys.toSet().difference(withoutFile).toList()..sort())
      '$name is on the not-yet-mounted list but '
          '${withFile.contains(name) ? 'has a resource file' : 'is not in the graph'}',
  ];
}

/// Reads the root at [rootPath]: its `pubspec.yaml`, `pubspec.lock` and
/// `buildkit.yaml`. A package counts when the lock resolves it by path (the
/// workspace's own packages) and it has a resource file or its pubspec
/// depends on Flutter. A direct
/// dev dependency counts too: the lock marks a package the product also
/// takes transitively as `direct dev` when the root names it for its tests,
/// so a root lists a test-only package with that reason.
WebworkResourceMounts webworkResourceMounts(String rootPath) {
  final rootName =
      (loadYaml(File(p.join(rootPath, 'pubspec.yaml')).readAsStringSync())
              as YamlMap)['name']
          as String;
  final lock =
      (loadYaml(File(p.join(rootPath, 'pubspec.lock')).readAsStringSync())
              as YamlMap)['packages']
          as YamlMap;
  final buildkit =
      loadYaml(File(p.join(rootPath, 'buildkit.yaml')).readAsStringSync())
          as YamlMap;
  final mounts = (buildkit['tom-resources'] as YamlMap)['mounts'] as YamlList;
  final withFile = <String>{};
  final withoutFile = <String>{};
  void classify(String name, String dir) {
    if (!Directory(p.join(dir, 'lib')).existsSync()) return;
    final file = File(p.join(dir, 'lib', 'resources', '${name}_en.json'));
    if (file.existsSync()) {
      withFile.add(name);
      return;
    }
    final pubspec = File(p.join(dir, 'pubspec.yaml')).readAsStringSync();
    if (pubspec.contains('sdk: flutter')) withoutFile.add(name);
  }

  classify(rootName, rootPath);
  for (final entry in lock.entries) {
    final info = entry.value as YamlMap;
    if (info['source'] != 'path') continue;
    final path = (info['description'] as YamlMap)['path'] as String;
    classify(entry.key as String, p.normalize(p.join(rootPath, path)));
  }
  return WebworkResourceMounts(
    mounted: {for (final m in mounts) (m as YamlMap)['package'] as String},
    withFile: withFile,
    withoutFile: withoutFile,
  );
}
