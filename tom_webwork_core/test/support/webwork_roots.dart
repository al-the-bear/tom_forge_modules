/// Where Webwork's packages are, for a suite of `tom_webwork_core`.
///
/// Webwork's packages live in two repositories: the libraries in
/// `tom_forge_modules` (`tom_ai/modules_forge`, the repository this package is
/// in, beside Forge's own packages) and the applications and their tooling in
/// `app_webwork`. Both are found by landmark, never by counting `..`: the
/// libraries' root is the nearest `tom_repository.yaml`, and the applications'
/// repository is the workspace's `app_webwork` (the workspace being the
/// nearest `buildkit_master.yaml`). A checkout of the libraries alone has no
/// applications' repository, and says so with null.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_test_support/roots.dart';

/// The libraries' repository, `tom_forge_modules`.
Directory webworkLibrariesRoot() => tomFindRepositoryRoot();

/// The applications' repository, `app_webwork`, or null when the run is not
/// inside a workspace that has one.
Directory? webworkApplicationsRoot() {
  final workspace = tomFindWorkspaceRoot();
  if (workspace == null) return null;
  final apps = Directory(p.join(workspace.path, 'app_webwork'));
  return apps.existsSync() ? apps : null;
}

/// The repositories that hold Webwork's packages: the libraries', then the
/// applications' when there is one.
List<Directory> webworkRepositoryRoots() => [
  webworkLibrariesRoot(),
  ?webworkApplicationsRoot(),
];

/// Every Webwork package directory — the `tom_webwork_*` folders with a
/// `pubspec.yaml` of both repositories — by name. Forge's packages beside the
/// libraries are not Webwork's.
Map<String, Directory> webworkPackageDirs() => {
  for (final root in webworkRepositoryRoots())
    for (final entity in root.listSync().whereType<Directory>())
      if (p.basename(entity.path).startsWith('tom_webwork_') &&
          File(p.join(entity.path, 'pubspec.yaml')).existsSync())
        p.basename(entity.path): entity,
};
