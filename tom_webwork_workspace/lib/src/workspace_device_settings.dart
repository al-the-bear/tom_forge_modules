/// D36 §13: what the Workspace browser keeps in **device** settings — its
/// roots, filters, presets and todo-file boards — bound to a device settings
/// file. A desktop host hands these to `tom_webwork_desktop`'s device binding
/// (`WebworkDeviceWorkspace`), which never names this package: a root that has
/// no Workspace browser — the browser root — then depends on none of it.
library;

import 'package:path/path.dart' as p;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_file_system/io.dart';
import 'package:tom_forge_quest_view/tom_forge_quest_view.dart'
    show forgeQuestFoldersUnder;
import 'package:tom_webwork_core/tom_webwork_core.dart' show WebworkDeviceKeys;

import 'workspace_browser.dart';
import 'workspace_settings.dart';

/// The Workspace browser's device settings.
extension WebworkWorkspaceDeviceSettings on WebworkWorkspaceBrowser {
  /// The quest folders under the registered roots: what an AI quest session
  /// can be bound to (D13 §12.8).
  Future<List<String>> questFolders() async => [
    for (final root in settings.roots)
      ...await forgeQuestFoldersUnder(TomLocalFileSystem(root.path), [
        p.absolute(root.path),
      ]),
  ]..sort();

  /// Binds the browser to [device]: adopted from the file without writing it,
  /// then written through [save] — the file's one writer queue, with the
  /// commit message it is given — as they change. With no device the browser
  /// starts on its defaults.
  Future<void> bindDeviceSettings(
    TomDeviceSettings? device,
    Future<bool> Function(String message) save,
  ) async {
    if (device == null) {
      await start();
      return;
    }
    write = (settings) async {
      device
        ..workspaceRoots = settings.encodeRoots()
        ..workspaceLastRoot = settings.lastRoot
        ..workspaceFilters = settings.encodeFilters()
        ..workspacePresets = settings.encodePresets()
        ..workspaceBoards = settings.encodeBoards();
      return save('Record the Webwork workspace roots');
    };
    await adopt(
      WebworkWorkspaceSettings.decode(
        roots: device.workspaceRoots,
        lastRoot: device.workspaceLastRoot,
        filters: device.workspaceFilters,
        presets: device.workspacePresets,
        boards: device.workspaceBoards,
      ),
    );
  }
}
