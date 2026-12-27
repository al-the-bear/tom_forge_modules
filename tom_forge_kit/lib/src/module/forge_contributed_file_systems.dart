/// File systems a module contributes beside the application's own: a file
/// the application's file system does not hold — a file another application
/// running on the kit keeps in a store of its own, such as a document's
/// attached office file — opens in the kit's editors when a module
/// contributes the file system holding it.
library;

import 'package:tom_file_system/tom_file_system.dart';

import '../kit/forge_kit_api.dart';
import '../kit/forge_kit_modules_host.dart';
import 'forge_kit_module.dart';

/// A module's file systems as a [ForgeModuleExtra]: each answers for the
/// URIs it holds (its `pathOf`), and an editor that asks
/// [forgeFileSystemFor] reads and writes such a file through it.
class ForgeFileSystemsExtra extends ForgeModuleExtra {
  const ForgeFileSystemsExtra(List<TomFileSystem> fileSystems)
    : super(kind: kindId, value: fileSystems);

  /// The kind of this extra.
  static const kindId = 'forge.kit.fileSystems';

  /// The file systems.
  List<TomFileSystem> get fileSystems => value as List<TomFileSystem>;
}

/// The file system [uri] is a file of: the application's file system when it
/// holds [uri], else the first file system a registered module contributes
/// ([ForgeFileSystemsExtra]) that holds it, else the application's (which
/// then answers that it does not hold it).
TomFileSystem forgeFileSystemFor(ForgeKitApi api, Uri uri) {
  final own = api.fileSystem;
  if (own.pathOf(uri) != null) return own;
  final modules = forgeKitModulesOf(api)?.allKitModules ?? const [];
  for (final module in modules) {
    for (final extra in module.extras) {
      if (extra.kind != ForgeFileSystemsExtra.kindId) continue;
      for (final fileSystem in extra.value as List<TomFileSystem>) {
        if (fileSystem.pathOf(uri) != null) return fileSystem;
      }
    }
  }
  return own;
}
