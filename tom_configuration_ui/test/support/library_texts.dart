/// The texts of the Forge libraries a tile shows, mounted at the root under
/// their package names as every application mounts them, with a test's own
/// entries ([extra], flat or nested) and [overrides] (full path → text,
/// replacing a library's wording) laid over them.
library;

import 'package:tom_resource_testing/tom_resource_testing.dart';

const _libraries = ['tom_configuration_ui', 'tom_forge_core', 'tom_forge_kit'];

Map<String, dynamic> libraryTexts([
  Map<String, dynamic> extra = const {},
  Map<String, String> overrides = const {},
]) {
  final texts = mergeTexts([
    for (final library in _libraries)
      PackageTexts.load(library, packageRoot: '../$library').mountedAt(),
    extra,
  ]);
  overrides.forEach((path, text) {
    final ids = path.split('.');
    var node = texts;
    for (final id in ids.take(ids.length - 1)) {
      node =
          node.putIfAbsent(id, () => <String, dynamic>{})
              as Map<String, dynamic>;
    }
    node[ids.last] = text;
  });
  return texts;
}
