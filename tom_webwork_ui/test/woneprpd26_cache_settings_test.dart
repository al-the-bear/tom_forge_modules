/// woneprpd26 — the D3 §3 cache's settings surface.
///
/// D3 §3.2 says the app MUST *offer* cache encryption, which is a statement
/// about a control and not about a cipher: a cipher nobody can switch on is
/// not offered. The cache tile is that control, with the quota beside it and
/// the action that empties the cache.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;

WebworkAppState buildState({WebworkCacheController? cache}) {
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
    cache: cache,
  );
}

const _cache = WebworkConfigurationIds.cache;
const _mib = 1 << 20;

void main() {
  testWidgets(
    'WONEPRPD26-U1: a build that keeps no cache on disk has no tile, and one '
    'that does has it [0929]',
    (tester) async {
      final without = buildState();
      addTearDown(without.dispose);
      expect(without.configuration.isAvailable(_cache), isFalse);

      // The same question, on a state that has the controller: the absence
      // above is the tile's decision.
      final state = buildState(cache: WebworkCacheController());
      addTearDown(state.dispose);
      expect(state.configuration.isAvailable(_cache), isTrue);
      await w17.pumpTile(tester, state, _cache);
      expect(w17.tileOf(_cache), findsOneWidget);
    },
  );

  testWidgets(
    'WONEPRPD26-U2: it shows the settings in force and what the cache holds '
    '[0929]',
    (tester) async {
      final state = buildState(
        cache: WebworkCacheController(
          settings: const TomCacheSettings(
            quotaBytes: 512 << 20,
            encrypted: true,
          ),
          heldBytes: () async => 3 << 20,
          location: '/tmp/cache',
        ),
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _cache);

      expect(w17.valueOf(state, _cache, 'quota'), 512 * _mib);
      expect(w17.valueOf(state, _cache, 'encrypted'), isTrue);
      final said = w17.said(await w17.stateOf(tester, state, _cache));
      expect(said, contains('Holding 3.0 MiB of 512.0 MiB.'));
      expect(said, contains('Kept in /tmp/cache.'));
    },
  );

  testWidgets(
    'WONEPRPD26-U3: a new limit and the switch are each applied through the '
    'root, which is told the whole setting [0929]',
    (tester) async {
      final applied = <TomCacheSettings>[];
      final state = buildState(
        cache: WebworkCacheController(
          persist: (settings) async {
            applied.add(settings);
            return true;
          },
        ),
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _cache);

      await w17.setSetting(tester, state, _cache, 'quota', 256 * _mib);
      await w17.setSetting(tester, state, _cache, 'encrypted', true);

      expect(applied, const [
        TomCacheSettings(quotaBytes: 256 << 20),
        TomCacheSettings(quotaBytes: 256 << 20, encrypted: true),
      ]);
      expect(
        w17.said(await w17.stateOf(tester, state, _cache)),
        isNot(contains('Applied, but not saved')),
      );
      expect(w17.valueOf(state, _cache, 'encrypted'), isTrue);
    },
  );

  testWidgets(
    'WONEPRPD26-U4: a limit that is not a size is refused, and nothing is '
    'applied [0929]',
    (tester) async {
      final applied = <TomCacheSettings>[];
      final state = buildState(
        cache: WebworkCacheController(
          persist: (settings) async {
            applied.add(settings);
            return true;
          },
        ),
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _cache);

      for (final value in <Object>[0, -3, 'plenty']) {
        expect(
          await w17.setSetting(tester, state, _cache, 'quota', value),
          isNotNull,
          reason: '$value',
        );
      }
      expect(applied, isEmpty);
    },
  );

  testWidgets(
    'WONEPRPD26-U5: a write that was refused is said, and the setting stays '
    'in force [0929]',
    (tester) async {
      final controller = WebworkCacheController(persist: (_) async => false);
      final state = buildState(cache: controller);
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _cache);
      expect(
        w17.said(await w17.stateOf(tester, state, _cache)),
        isNot(contains('Applied, but not saved')),
      );

      await w17.setSetting(tester, state, _cache, 'encrypted', true);

      expect(
        w17.said(await w17.stateOf(tester, state, _cache)),
        contains('Applied, but not saved'),
      );
      expect(controller.settings.encrypted, isTrue);
    },
  );

  testWidgets('WONEPRPD26-U6: emptying the cache calls the root and '
      're-measures [0929]', (tester) async {
    var holding = 5 << 20;
    var cleared = 0;
    final state = buildState(
      cache: WebworkCacheController(
        heldBytes: () async => holding,
        clear: () async {
          cleared++;
          holding = 0;
        },
      ),
    );
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _cache);
    expect(
      w17.said(await w17.stateOf(tester, state, _cache)),
      startsWith('Holding 5'),
    );
    expect(w17.isEditable(state, _cache, 'clear'), isTrue);

    final result = await w17.runAction(
      tester,
      state,
      _cache,
      'clear',
      'webwork.cache.clear',
    );

    expect(result.outcome, ForgeActionOutcome.success);
    expect(w17.resultText(result), 'Emptied.');
    expect(cleared, 1);
    expect(
      w17.said(await w17.stateOf(tester, state, _cache)),
      startsWith('Holding 0'),
    );
  });

  testWidgets('WONEPRPD26-U7: with nothing to empty it with, the action is '
      'there and disabled [0929]', (tester) async {
    final state = buildState(cache: WebworkCacheController());
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _cache);

    expect(w17.isShown(state, _cache, 'clear'), isTrue);
    expect(w17.isEditable(state, _cache, 'clear'), isFalse);
  });

  testWidgets('WONEPRPD26-U8: the Configuration area carries the tile [0929]', (
    tester,
  ) async {
    final state = buildState(cache: WebworkCacheController());
    addTearDown(state.dispose);
    tester.view.physicalSize = const Size(1400, 4000);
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
    await w17.loadValues(tester, state);
    await tester.pumpAndSettle();
    expect(w17.tileOf(_cache), findsOneWidget);
  });
}
