/// The kit a standalone Webwork root runs on (D4 §2.2, §2.4): Forge's
/// default kit around the area layout's editor host, the root's state store
/// and its file system, holding Webwork's actions (`webworkKitActions`).
library;

import 'package:tom_file_system/tom_file_system.dart'
    show TomFileSystem, TomMemoryFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show DefaultKitApi, ForgeStateStore;

import '../actions/kit_actions.dart';
import '../configuration/webwork_configuration.dart'
    show WebworkConfigurationModule;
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
}) {
  final api = DefaultKitApi(
    editorHost: app.areaLayout,
    fileSystem: fileSystem ?? TomMemoryFileSystem(),
    stateStore: stateStore,
  );
  registerWebworkKitActions(api, app);
  // The settings as configuration descriptions, for whatever reads the
  // kit's configuration (D4 §2.1, C17).
  api.registerModule(WebworkConfigurationModule(app.configuration));
  // The editor in front of the area on show is the kit's active editor: what
  // its standard actions (undo, redo) and the icon bar act on, also while
  // the focus is in a panel.
  final sink = api.state;
  void follow() {
    final editor = app.areaLayout.activeEditor.value;
    if (editor != null) sink.addOpenEditor(editor);
    sink.setActiveEditor(editor);
  }

  app.areaLayout.activeEditor.addListener(follow);
  follow();
  return api;
}
