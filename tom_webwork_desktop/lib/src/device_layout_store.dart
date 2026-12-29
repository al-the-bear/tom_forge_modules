/// The area layout's state store over a device settings file (D4 §2.7, D3
/// §1.1): the kit's `ForgeStateStore` the layout writes through, with no
/// workspace folder.
library;

import 'dart:convert';

import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeStateStore;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart'
    show webworkMigrateEditingArea;

/// The layout's [ForgeStateStore] over [device], every write saved with
/// [save] (answering whether it landed).
///
/// - `workspaceLayout`: the area layout's document, as the device's
///   `workspaceLayout` mapping. A mapping stored before the area layout (the
///   editing area alone) reads as the Documents area with the old side panel
///   width as its left panel's; one stored before the tabs moved into the
///   area layout (`documents`, `panes`, `activePane`) reads with them as the
///   Documents area's open documents and panes
///   (`webworkMigrateEditingArea`). A write that changes nothing is not
///   saved.
/// - every other key (`areaBar`, `forge.rightPanel.layouts`): the device key
///   of that name, verbatim.
class WebworkDeviceLayoutStore implements ForgeStateStore {
  WebworkDeviceLayoutStore(this.device, {required this.save});

  final TomDeviceSettings device;

  /// Persists the device file; [message] says why.
  final Future<bool> Function(String message) save;

  /// The area that held the editing area before the area layout.
  static const _documentsArea = 'documents';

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
      return width == null ? null : _withArea(const {}, width);
    }
    final layout = stored.containsKey('areas')
        ? stored
        // Stored before the area layout: the editing area alone.
        : _withArea(stored, device.sidePanelWidth);
    return webworkMigrateEditingArea(layout, area: _documentsArea);
  }

  Map<String, Object?> _withArea(Map<String, Object?> editing, double? width) =>
      {
        ...editing,
        'area': _documentsArea,
        'areas': {
          _documentsArea: {
            if (width != null) 'left': {'width': width},
          },
        },
      };

  @override
  Future<void> write(String key, Object? document) {
    if (key == layoutKey) {
      final next = document is Map
          ? {
              for (final entry in document.entries)
                if (entry.key is String) entry.key as String: entry.value,
            }
          : null;
      final unchanged =
          jsonEncode(next) == jsonEncode(device.workspaceLayout) &&
          (document == null || device.sidePanelWidth == null);
      if (unchanged) return _last;
      device.workspaceLayout = next == null || next.isEmpty ? null : next;
      // The width the side panel had before the area layout is the Documents
      // area's now: once the layout has written its own, the old key goes.
      if (document != null) device.sidePanelWidth = null;
    } else {
      if (jsonEncode(device[key]) == jsonEncode(document)) return _last;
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
