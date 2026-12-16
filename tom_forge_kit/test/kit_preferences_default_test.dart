/// forgemods9: the kit keeps its preferences in memory unless it is given a
/// store, and carries no preferences plugin: an application that only uses
/// kit components (Webwork's desktop root through the quest view) resolves
/// no `shared_preferences`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

void main() {
  test('FMODS9-K1: without a store the preferences are kept in memory, for '
      'the run', () async {
    final preferences = ForgeKitPreferences();
    expect(preferences.stateStore, isA<ForgeMemoryStateStore>());
    await preferences.load();
    preferences.addDeletedBinding('a.gone');
    await preferences.flushed();
    expect(
      await preferences.stateStore.read('forge.shortcuts.deletedBindings'),
      '["a.gone"]',
    );
    expect(
      ForgeKitPreferences().stateStore,
      isNot(same(preferences.stateStore)),
    );
  });

  test('FMODS9-K2: the kit takes no shared_preferences, not even for its '
      'tests', () {
    // A package entry is a key indented by two spaces under a section.
    final names = [
      for (final line in File('pubspec.yaml').readAsLinesSync())
        if (RegExp(r'^  ([a-z_0-9]+):').firstMatch(line) case final m?)
          m.group(1)!,
    ];
    expect(names, contains('tom_forge_core'), reason: 'the list was read');
    expect(
      names.where((n) => n.startsWith('shared_preferences')),
      isEmpty,
      reason: 'the shared_preferences store is tom_forge_kit_preferences\'',
    );
  });
}
