/// The kit API a standalone Webwork root draws its editors with (D4 §2.2):
/// Forge's default kit around the area layout's editor host, the root's
/// state store and its file system.
library;

import 'package:tom_file_system/tom_file_system.dart'
    show TomFileSystem, TomMemoryFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show DefaultKitApi, ForgeStateStore;

import '../shell/app_state.dart';

/// A kit API for [app]'s editors: its area layout as the editor host,
/// [fileSystem] as the kit's file system (default an empty one in memory:
/// Webwork's editors read and write through its own stores, not the kit's),
/// [stateStore] where the kit keeps its preferences (null: for the run
/// only). The root builds it and sets it as `app.kitApi`, which disposes it
/// with the app.
DefaultKitApi webworkKitApi(
  WebworkAppState app, {
  TomFileSystem? fileSystem,
  ForgeStateStore? stateStore,
}) => DefaultKitApi(
  editorHost: app.areaLayout,
  fileSystem: fileSystem ?? TomMemoryFileSystem(),
  stateStore: stateStore,
);
