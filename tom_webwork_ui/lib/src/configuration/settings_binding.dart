/// Where Webwork's configuration descriptions keep their values (D4 §2.1,
/// C17): a `ForgeSettingBinding` per D3 §1.1 scope, whose documents are the
/// settings groups. A group is read from, and written through, the
/// controller that holds it in the app state, so a value stays stored where
/// it is today — the settings container, the device file — and takes effect
/// the way the old per-field widgets made it take effect.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_forge_core/tom_forge_core.dart';

/// One settings group as a document of a [WebworkSettingsBinding]: how it is
/// read as a map, how a map is applied, and what tells of a change made
/// elsewhere.
class WebworkSettingsGroupAdapter {
  const WebworkSettingsGroupAdapter({
    required this.read,
    required this.write,
    this.changes,
  });

  /// The group as the description's storage paths address it.
  final Map<String, Object?> Function() read;

  /// Applies [document] (null: the group's defaults) and keeps it where the
  /// group is kept. Throws for a document the group refuses; nothing is
  /// applied then.
  final Future<void> Function(Map<String, Object?>? document) write;

  /// Notifies when the group changes outside the tiles.
  final Listenable? changes;
}

/// A binding over settings groups, keyed by group name.
class WebworkSettingsBinding extends ForgeSettingBinding {
  WebworkSettingsBinding(this.id, this.groups);

  /// The binding of the user settings (the D3 §1.1 synced scope).
  static const userSettings = 'webwork.userSettings';

  /// The binding of this device's settings.
  static const deviceSettings = 'webwork.deviceSettings';

  @override
  final String id;

  /// The groups, by the key their storages name.
  final Map<String, WebworkSettingsGroupAdapter> groups;

  final StreamController<String> _changes = StreamController.broadcast();
  final List<VoidCallback> _unlisten = [];
  bool _watching = false;

  @override
  Future<Object?> read(String key) async => groups[key]?.read();

  @override
  Future<void> write(String key, Object? document) async {
    final group = groups[key];
    if (group == null) {
      throw StateError('$id has no settings group "$key"');
    }
    await group.write(
      document == null ? null : Map<String, Object?>.from(document as Map),
    );
  }

  @override
  Stream<String>? watch() {
    if (!_watching) {
      _watching = true;
      for (final MapEntry(:key, :value) in groups.entries) {
        final changes = value.changes;
        if (changes == null) continue;
        void tell() {
          if (!_changes.isClosed) _changes.add(key);
        }

        changes.addListener(tell);
        _unlisten.add(() => changes.removeListener(tell));
      }
    }
    return _changes.stream;
  }

  /// Stops following the groups.
  void dispose() {
    for (final unlisten in _unlisten) {
      unlisten();
    }
    _unlisten.clear();
    unawaited(_changes.close());
  }
}
