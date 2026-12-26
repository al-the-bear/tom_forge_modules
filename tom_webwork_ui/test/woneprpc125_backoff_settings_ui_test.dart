/// WONEPRPC125 — the rate-limit backoff is editable in the sync settings.
///
/// Exposed rather than left settings-file-only because the file is an
/// encrypted KDBX container nobody hand-edits: "file-only" would have meant
/// "unreachable". These tests hold the guards that make exposing it safe,
/// on the sync tile's `backoff` group.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;
import 'woneprp12_sync_widgets_test.dart' as w12;

const _sync = WebworkConfigurationIds.sync;

void main() {
  testWidgets(
    'C125-UI-1: collapsed by default, and the measured defaults in force',
    (tester) async {
      final state = w12.buildState();
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _sync);

      expect(find.text('Rate-limit backoff (advanced)'), findsOneWidget);
      expect(
        find.text('Throttle wait'),
        findsNothing,
        reason: 'advanced, so not in the way of the common settings',
      );
      for (final id in [
        'backoff.throttle',
        'backoff.block',
        'backoff.jitter',
      ]) {
        expect(w17.isStored(state, _sync, id), isFalse, reason: id);
      }
      expect(w17.valueOf(state, _sync, 'backoff.throttle'), 60);
      expect(w17.valueOf(state, _sync, 'backoff.block'), 300);
      expect(w17.valueOf(state, _sync, 'backoff.jitter'), 25);
    },
  );

  testWidgets('C125-UI-2: an edit is applied to the loop and persisted', (
    tester,
  ) async {
    final written = <WebworkSyncSettings>[];
    final state = w12.buildState(
      persistSettings: (s) async {
        written.add(s);
        return true;
      },
    );
    addTearDown(state.dispose);
    await w17.pumpTile(tester, state, _sync);

    await w17.setSetting(tester, state, _sync, 'backoff.throttle', 90);
    // Stored in seconds, shown in minutes.
    await w17.setSetting(tester, state, _sync, 'backoff.block', 40 * 60);
    await w17.setSetting(tester, state, _sync, 'backoff.jitter', 50);

    const expected = TomBackoffPolicy(
      throttleFallback: Duration(seconds: 90),
      blockFallback: Duration(minutes: 40),
      jitterPercent: 50,
    );
    expect(
      state.sync.settings.backoff,
      expected,
      reason: 'the scheduler holds it, and hands it to every backend',
    );
    expect(written.last.backoff, expected);
  });

  testWidgets(
    'C125-UI-3: an inverted pair is refused with the reason, and nothing '
    'is applied',
    (tester) async {
      final state = w12.buildState();
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _sync);

      // The block wait defaults to five minutes: ten minutes of throttle
      // inverts the pair.
      await w17.setSetting(tester, state, _sync, 'backoff.throttle', 600);

      expect(state.sync.settings.backoff, TomBackoffPolicy.defaults);
      expect(
        w17.said(await w17.stateOf(tester, state, _sync)),
        contains(
          'Not saved: the block wait must not be shorter than the throttle '
          'wait.',
        ),
      );
      expect(
        w17.valueOf(state, _sync, 'backoff.throttle'),
        60,
        reason: 'the tile shows what is in force, not what was refused',
      );
    },
  );

  testWidgets('C125-UI-4: the measured defaults are a reset away', (
    tester,
  ) async {
    final state = w12.buildState();
    addTearDown(state.dispose);
    state.sync.applySettings(
      state.sync.settings.copyWith(
        backoff: const TomBackoffPolicy(jitterPercent: 5),
      ),
    );
    await w17.pumpTile(tester, state, _sync);
    expect(w17.valueOf(state, _sync, 'backoff.jitter'), 5);
    expect(w17.isStored(state, _sync, 'backoff.jitter'), isTrue);

    await tester.runAsync(() async {
      await state.configuration.values.reset(
        w17.settingOf(_sync, 'backoff.jitter'),
      );
      await state.configuration.values.flushed();
    });
    await tester.pump();

    expect(state.sync.settings.backoff, TomBackoffPolicy.defaults);
    expect(w17.valueOf(state, _sync, 'backoff.jitter'), 25);
    expect(
      w17.isStored(state, _sync, 'backoff.jitter'),
      isFalse,
      reason: 'nothing to restore once the defaults are in force',
    );
  });
}
