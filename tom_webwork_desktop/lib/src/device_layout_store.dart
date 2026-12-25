/// The area layout's state store over a device settings file (D4 §2.7, D3
/// §1.1): the kit's `ForgeStateStore` the layout writes through, with no
/// workspace folder.
library;

import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeStateStore;
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The entries of the `workspaceLayout` mapping that are the editing area's
/// (`WebworkWorkspaceLayout.encode`): the open documents and the panes. The
/// area layout's entries (the area on show, each area's panels) sit beside
/// them; each writer keeps the other's.
const webworkEditingAreaEntries = {'documents', 'panes', 'activePane'};

/// The layout's [ForgeStateStore] over [device], every write saved with
/// [save] (answering whether it landed).
///
/// - `workspaceLayout`: the area layout's entries, merged into the device's
///   `workspaceLayout` mapping beside the editing area's
///   ([webworkEditingAreaEntries]), which this store never touches; a null
///   document removes only the layout's entries. A mapping stored before the
///   area layout (the editing area alone) reads as the Documents area with
///   the old side panel width as its left panel's.
/// - every other key (`areaBar`, `forge.rightPanel.layouts`): the device key
///   of that name, verbatim.
class WebworkDeviceLayoutStore implements ForgeStateStore {
  WebworkDeviceLayoutStore(this.device, {required this.save});

  final TomDeviceSettings device;

  /// Persists the device file; [message] says why.
  final Future<bool> Function(String message) save;

  /// The area that held the editing area before the area layout.
  static const documentsArea = 'documents';

  /// The key the area layout writes its layout under: the device key of the
  /// same name, which `device.workspaceLayout` reads.
  static const layoutKey = 'workspaceLayout';

  Future<void> _last = Future<void>.value();

  @override
  Future<Object?> read(String key) async {
    if (key != layoutKey) return device[key];
    final stored = device.workspaceLayout;
    if (stored == null) {
      final width = device.sidePanelWidth;
      return width == null ? null : _migrated(const {}, width);
    }
    if (stored.containsKey('areas')) return stored;
    // Stored before the area layout: the editing area alone.
    return _migrated(stored, device.sidePanelWidth);
  }

  Map<String, Object?> _migrated(Map<String, Object?> editing, double? width) =>
      {
        ...editing,
        'area': documentsArea,
        'areas': {
          documentsArea: {
            if (width != null) 'left': {'width': width},
          },
        },
      };

  @override
  Future<void> write(String key, Object? document) {
    if (key == layoutKey) {
      final editing = {
        for (final entry in (device.workspaceLayout ?? const {}).entries)
          if (webworkEditingAreaEntries.contains(entry.key))
            entry.key: entry.value,
      };
      final merged = {
        ...editing,
        if (document is Map)
          for (final entry in document.entries)
            if (entry.key is String &&
                !webworkEditingAreaEntries.contains(entry.key))
              entry.key as String: entry.value,
      };
      device.workspaceLayout = merged.isEmpty ? null : merged;
      // The width the side panel had before the area layout is the Documents
      // area's now: once the layout has written its own, the old key goes.
      if (document != null) device.sidePanelWidth = null;
    } else {
      device[key] = document;
    }
    // Writes of one key are stored in the order they were started.
    final saved = _last.then((_) async {
      await save('Record the Webwork layout');
    });
    _last = saved;
    return saved;
  }

  @override
  Future<List<String>> keys({String prefix = ''}) async => [
    for (final key in device.keys)
      if (key.startsWith(prefix)) key,
  ]..sort();

  @override
  Future<void> flushed() => _last;
}
