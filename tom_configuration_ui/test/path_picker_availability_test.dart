/// A path picker that declines some settings (`canPickPath`): a host that
/// can pick an executable but not a folder offers *Browse* for its file and
/// tool paths and not for its folder paths, in one scope.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'support/library_texts.dart';

const _node = ForgePathSetting(
  id: 'node',
  storage: ForgeSettingStorage('demo.paths', path: ['node']),
  label: ForgeText.literal('Node.js'),
);

const _trail = ForgePathSetting(
  id: 'trail',
  storage: ForgeSettingStorage('demo.paths', path: ['trail']),
  label: ForgeText.literal('Trail directory'),
  pathKind: ForgePathKind.folder,
);

const _pandoc = ForgeToolPathSetting(
  id: 'pandoc',
  storage: ForgeSettingStorage('demo.paths', path: ['pandoc']),
  label: ForgeText.literal('Pandoc'),
  detector: 'demo.detector',
  checkWhenShown: false,
);

const _cache = ForgeToolPathSetting(
  id: 'cache',
  storage: ForgeSettingStorage('demo.paths', path: ['cache']),
  label: ForgeText.literal('Cache folder'),
  detector: 'demo.detector',
  pathKind: ForgePathKind.folder,
  checkWhenShown: false,
);

final _description = ForgeConfigurationDescription(
  id: 'demo.paths',
  title: const ForgeText.literal('Paths'),
  sections: [
    ForgeSettingsSection(
      id: 'paths',
      title: const ForgeText.literal('Paths'),
      settings: const [_node, _trail, _pandoc, _cache],
    ),
  ],
);

Finder _entry(ForgeSetting<Object> setting) => find.byKey(
  ValueKey('forge.configuration.setting.${forgeSettingEntryKey(setting)}'),
);

Finder _browseOf(ForgeSetting<Object> setting) =>
    find.descendant(of: _entry(setting), matching: find.text('Browse…'));

void main() {
  setUp(
    () => TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(libraryTexts()),
    ),
  );
  tearDown(TomTextResourceProvider.clearAppResourceProvider);

  Future<ForgeConfigurationValues> start(
    WidgetTester tester, {
    required ForgePathPicker pickPath,
    ForgePathPickerAvailability? canPickPath,
    bool onTile = false,
  }) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final values = ForgeConfigurationValues(
      ForgeMemoryStateStore(),
      descriptions: [_description],
      hooks: ForgeSettingHooks(
        detectors: [
          ForgeCallbackDetector(
            id: 'demo.detector',
            onCheck: (_, _, _) async => const ForgeDetectedCandidate.missing(),
            onDetect: (_, _) async => const [],
          ),
        ],
      ),
    );
    addTearDown(values.dispose);
    await tester.runAsync(values.load);
    final ref = ForgeConfigurationSectionRef(
      _description,
      _description.sections.single,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeConfigurationScope(
            values: values,
            pickPath: onTile ? null : pickPath,
            canPickPath: onTile ? null : canPickPath,
            child: SingleChildScrollView(
              child: onTile
                  ? ForgeConfigurationTile.of(
                      ref,
                      pickPath: pickPath,
                      canPickPath: canPickPath,
                    )
                  : ForgeConfigurationTile.of(ref),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return values;
  }

  testWidgets('without canPickPath every path and tool path can be browsed', (
    tester,
  ) async {
    await start(tester, pickPath: (_, _) async => null);
    for (final setting in [_node, _trail, _pandoc, _cache]) {
      expect(_browseOf(setting), findsOneWidget, reason: setting.id);
    }
  });

  testWidgets('a scope\'s picker declines the folder paths: Browse only '
      'where it picks, and it is asked with the setting', (tester) async {
    final asked = <String>[];
    final picked = <String>[];
    final values = await start(
      tester,
      pickPath: (setting, current) async {
        picked.add(setting.id);
        return '/usr/local/bin/${setting.id}';
      },
      canPickPath: (setting) {
        asked.add(setting.id);
        return setting.pathKind == ForgePathKind.file;
      },
    );
    expect(_browseOf(_node), findsOneWidget);
    expect(_browseOf(_trail), findsNothing);
    expect(_browseOf(_pandoc), findsOneWidget);
    expect(_browseOf(_cache), findsNothing);
    expect(asked, containsAll(['node', 'trail', 'pandoc', 'cache']));

    await tester.tap(_browseOf(_node));
    await tester.pumpAndSettle();
    await tester.tap(_browseOf(_pandoc));
    await tester.pumpAndSettle();
    await tester.runAsync(values.flushed);
    expect(picked, ['node', 'pandoc']);
    expect(values.valueOf(_node), '/usr/local/bin/node');
    expect(values.valueOf(_pandoc), '/usr/local/bin/pandoc');
  });

  testWidgets('a tile\'s own picker comes with its own canPickPath', (
    tester,
  ) async {
    await start(
      tester,
      onTile: true,
      pickPath: (_, _) async => null,
      canPickPath: (setting) => setting.id == 'trail',
    );
    expect(_browseOf(_node), findsNothing);
    expect(_browseOf(_trail), findsOneWidget);
    expect(_browseOf(_pandoc), findsNothing);
    expect(_browseOf(_cache), findsNothing);
  });
}
