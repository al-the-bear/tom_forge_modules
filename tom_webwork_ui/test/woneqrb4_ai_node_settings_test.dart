/// woneqrb4 — the AI tile carries the Node.js path as a tool path and shows
/// what discovery finds (spec_ai_integration §9 `ai.nodePath`).
///
/// Unlike the workspace pin, a path is something a user can know, so the
/// field is typeable; its detector shows what the search finds without it,
/// so an override is an informed one, and its browse button opens the host's
/// executable dialog — only where the host has one. The setting is absent in
/// a build with no standalone transport: nothing would run on it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart'
    show forgeSettingEntryKey;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_llm/tom_llm.dart';

import 'woneb17_typed_settings_test.dart' as w17;

/// A host that offers no commands worth running but can put up the
/// executable dialog — the capability the Choose button turns on.
class _PickingHost implements WebworkShellActions, WebworkExecutablePicker {
  _PickingHost(this.answer);

  final String? answer;
  int picks = 0;

  @override
  Future<String?> pickExecutable(BuildContext context) async {
    picks++;
    return answer;
  }

  @override
  Future<void> newDocument(BuildContext context) async {}
  @override
  Future<void> openDocument(BuildContext context) async {}
  @override
  Future<void> saveDocumentAs(BuildContext context, {String? locator}) async {}
  @override
  Future<void> importICalendar(BuildContext context) async {}
  @override
  Future<void> exportICalendar(BuildContext context) async {}
  @override
  Future<void> printSection(BuildContext context, {String? sectionId}) async {}
  @override
  Future<void> copyWithFormatting(
    BuildContext context, {
    String? sectionId,
  }) async {}
}

const _found = LlmNodeResolution(
  executable: '/Users/tester/.nvm/versions/node/v25.6.1/bin/node',
  version: 'v25.6.1',
  looked: [
    LlmNodeCandidate(
      path: '/Users/tester/.nvm/versions/node/v25.6.1/bin/node',
      source: LlmNodeSource.nvm,
      outcome: LlmNodeLookOutcome.accepted,
      version: 'v25.6.1',
      major: 25,
    ),
  ],
  setting: null,
  pathEntries: ['/usr/bin'],
);

const _nothing = LlmNodeResolution(
  executable: null,
  version: null,
  looked: [
    LlmNodeCandidate(
      path: '/usr/local/bin/node',
      source: LlmNodeSource.usrLocal,
      outcome: LlmNodeLookOutcome.tooOld,
      version: 'v16.17.0',
      major: 16,
    ),
  ],
  setting: null,
  pathEntries: ['/usr/bin'],
);

WebworkAppState _state({
  Future<LlmNodeResolution> Function(WebworkAiSettings)? discoverNode,
  Future<bool> Function(WebworkAiSettings)? persist,
  WebworkAiSettings settings = WebworkAiSettings.defaults,
  WebworkShellActions? actions,
  TomAiTrailController? aiTrail,
}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
    actions: actions,
    aiTrail: aiTrail,
    ai: WebworkAiController(
      // The section exists only where a hosted transport does.
      discoverWorkspaces: () async => const [],
      discoverNode: discoverNode,
      persistSettings: persist,
      settings: settings,
    ),
  );
}

const _aiGroup = WebworkConfigurationIds.ai;

ForgeToolPathSetting get _node =>
    w17.settingOf(_aiGroup, 'nodePath') as ForgeToolPathSetting;

void main() {
  group('woneqrb4 the Node.js path in the AI tile', () {
    testWidgets('WONEQRB4-30: the path is shown where a standalone transport '
        'exists, and browsing only where the host can pick a file', (
      tester,
    ) async {
      final state = _state(discoverNode: (_) async => _found);
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      expect(w17.isShown(state, _aiGroup, 'nodePath'), isTrue);
      expect(find.text('Node.js for the AI server'), findsOneWidget);
      expect(
        state.configuration.groups.filePathPicker,
        isNull,
        reason: 'no host capability is bound, so no button promises one',
      );
    });

    testWidgets('WONEQRB4-31: without a standalone transport the setting is '
        'absent, not empty', (tester) async {
      final state = _state();
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      expect(w17.isShown(state, _aiGroup, 'nodePath'), isFalse);
      expect(find.text('Node.js for the AI server'), findsNothing);
      expect(find.text('VS Code window'), findsOneWidget);
    });

    testWidgets('WONEQRB4-32: a typed path is applied and persisted; an empty '
        'one is "discover" again', (tester) async {
      final written = <WebworkAiSettings>[];
      final state = _state(
        discoverNode: (_) async => _found,
        persist: (settings) async {
          written.add(settings);
          return true;
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      await w17.setSetting(
        tester,
        state,
        _aiGroup,
        'nodePath',
        ' /opt/node22/bin/node ',
      );

      expect(
        state.ai.settings.nodePath,
        '/opt/node22/bin/node',
        reason: 'trimmed, and applied as a setting',
      );
      expect(written.last.nodePath, '/opt/node22/bin/node');
      expect(
        WebworkAiSettings.decode(written.last.encode()).nodePath,
        '/opt/node22/bin/node',
        reason: 'the value has to survive the fragment, not just the object',
      );

      await w17.setSetting(tester, state, _aiGroup, 'nodePath', '');
      expect(state.ai.settings.nodePath, isNull);
      expect(
        written.last.encode(),
        isEmpty,
        reason: 'discover states nothing, rather than stating ""',
      );
    });

    testWidgets('WONEQRB4-33: detection runs the search without the setting, '
        'a check runs it over the path given, and both say what they found', (
      tester,
    ) async {
      final asked = <String?>[];
      final state = _state(
        discoverNode: (settings) async {
          asked.add(settings.nodePath);
          return settings.nodePath == null ? _found : _nothing;
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);
      asked.clear();

      final found = (await tester.runAsync(
        () => state.configuration.values.detectToolPath(_node),
      ))!;
      expect(asked, [null]);
      expect(found.single.value, _found.executable);
      expect(found.single.level, ForgeStatusLevel.ok);
      expect(
        found.single.version,
        'v25.6.1',
        reason: 'the user sees which Node the app will run',
      );

      final checked = (await tester.runAsync(
        () => state.configuration.values.checkToolPath(
          _node,
          value: '/usr/local/bin/node',
        ),
      ))!;
      expect(asked, [null, '/usr/local/bin/node']);
      expect(checked.level, ForgeStatusLevel.error);
      expect(
        webworkConfigurationTextScope().resolve(checked.message!),
        'No Node.js 20 or later was found.',
      );
      expect(
        checked.reason,
        contains('v16.17.0, below 20'),
        reason: 'THE POINT: the report names what was there',
      );
    });

    testWidgets('WONEQRB4-34: browsing runs the host\'s picker over the panel, '
        'and the chosen path becomes the setting', (tester) async {
      final host = _PickingHost('/opt/homebrew/bin/node');
      final written = <WebworkAiSettings>[];
      final state = _state(
        discoverNode: (_) async => _found,
        actions: host,
        persist: (settings) async {
          written.add(settings);
          return true;
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      final pick = state.configuration.groups.filePathPicker!;
      final chosen = await pick(
        const ForgePathSetting(
          id: 'nodePath',
          storage: ForgeSettingStorage.none(),
          label: ForgeText.literal('node'),
        ),
        '',
      );
      expect(host.picks, 1);
      expect(chosen, '/opt/homebrew/bin/node');
      // The editor writes what the picker answered.
      await w17.setSetting(tester, state, _aiGroup, 'nodePath', chosen);
      expect(state.ai.settings.nodePath, '/opt/homebrew/bin/node');
      expect(written.last.nodePath, '/opt/homebrew/bin/node');
      expect(
        w17.valueOf(state, _aiGroup, 'nodePath'),
        '/opt/homebrew/bin/node',
      );
    });

    testWidgets('WONEQRB4-35: a cancelled picker changes nothing', (
      tester,
    ) async {
      final host = _PickingHost(null);
      final state = _state(
        discoverNode: (_) async => _found,
        actions: host,
        settings: const WebworkAiSettings(nodePath: '/x/node'),
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _aiGroup);

      expect(
        w17.valueOf(state, _aiGroup, 'nodePath'),
        '/x/node',
        reason: 'the stored setting is what the field starts with',
      );
      final chosen = await state.configuration.groups.filePathPicker!(
        const ForgePathSetting(
          id: 'nodePath',
          storage: ForgeSettingStorage.none(),
          label: ForgeText.literal('node'),
        ),
        '/x/node',
      );
      expect(host.picks, 1);
      expect(chosen, isNull);
      expect(state.ai.settings.nodePath, '/x/node');
    });

    test('WONEQRB4-36: a search that throws is kept as nothing found, never '
        'as an error the tile has to catch', () async {
      final controller = WebworkAiController(
        discoverNode: (_) async => throw StateError('no machine'),
        settings: const WebworkAiSettings(nodePath: '/x/node'),
      );
      addTearDown(controller.dispose);
      await controller.refreshNode();
      expect(controller.isDiscoveringNode, isFalse);
      expect(controller.nodeDiscovery?.found, isFalse);
      expect(controller.nodeDiscovery?.setting, '/x/node');
    });
  });

  group('wwpathpick1 Browse on the panel\'s scope', () {
    Finder entryOf(ForgeSetting<Object> setting) => find.byKey(
      ValueKey('forge.configuration.setting.${forgeSettingEntryKey(setting)}'),
    );

    /// The Browse button's label: its English text, or its text id where
    /// the configuration UI's texts are not mounted (this suite).
    final browseLabel = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          (w.data == 'Browse…' ||
              w.data == 'tom_configuration_ui.controls.browseButton.label'),
    );

    Finder browseIn(ForgeSetting<Object> setting) =>
        find.descendant(of: entryOf(setting), matching: browseLabel);

    Future<WebworkAppState> pumpPanel(
      WidgetTester tester,
      WebworkShellActions? actions,
    ) async {
      final trail = TomAiTrailController(trails: LlmTrails())
        ..applyDirectory = (_) async => true;
      final state = _state(
        discoverNode: (_) async => _found,
        actions: actions,
        aiTrail: trail,
      );
      addTearDown(state.dispose);
      tester.view.physicalSize = const Size(1400, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: WebworkAppScope(
            state: state,
            child: const Scaffold(body: WebworkConfigurationPanel()),
          ),
        ),
      );
      await tester.runAsync(state.configuration.load);
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('WWPATHPICK1-1: every file and tool path offers Browse with '
        'the host\'s executable picker; the AI trail\'s folder shows none '
        '[1229]', (tester) async {
      final host = _PickingHost('/opt/homebrew/bin/node');
      await pumpPanel(tester, host);
      final directory = w17.settingOf(
        WebworkConfigurationIds.aiTrail,
        'directory',
      );
      expect(entryOf(_node), findsOneWidget);
      expect(entryOf(directory), findsOneWidget);

      // Every path setting of Webwork's configuration, by its kind.
      final paths = [
        for (final description in webworkConfigurationDescriptions)
          for (final setting in description.settings)
            if (setting is ForgePathSetting || setting is ForgeToolPathSetting)
              setting,
      ];
      expect(paths, containsAll([_node, directory]));
      for (final setting in paths) {
        if (entryOf(setting).evaluate().isEmpty) continue;
        final kind = setting is ForgePathSetting
            ? setting.pathKind
            : (setting as ForgeToolPathSetting).pathKind;
        expect(
          browseIn(setting),
          kind == ForgePathKind.file ? findsOneWidget : findsNothing,
          reason: '${setting.id} (${kind.name})',
        );
      }

      // Browse runs the host's picker.
      await tester.tap(browseIn(_node));
      await tester.pumpAndSettle();
      expect(host.picks, 1);
    });

    testWidgets('WWPATHPICK1-2: a host without a picker offers Browse '
        'nowhere [1229]', (tester) async {
      await pumpPanel(tester, null);
      expect(entryOf(_node), findsOneWidget);
      expect(browseLabel, findsNothing);
    });
  });
}
