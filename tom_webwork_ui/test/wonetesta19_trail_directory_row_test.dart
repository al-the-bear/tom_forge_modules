/// wonetesta19 — D13 §12.6: the AI trail tile under This device names where
/// the trail files go and why, and moves them: a directory set, or the
/// default restored by a reset.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_llm/tom_llm.dart';

import 'woneb17_typed_settings_test.dart' as w17;

void main() {
  testWidgets('WONETESTA19-S1: the row shows the directory with its rule, '
      'applies a typed one and restores the default [1012]', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final applied = <String?>[];
    final trail = TomAiTrailController(trails: LlmTrails())
      ..showDirectory(const TomAiTrailDirectoryInfo(
          path: '/home/u/notes', reason: 'the directory the app was opened from'));
    trail.applyDirectory = (path) async {
      applied.add(path);
      trail.showDirectory(TomAiTrailDirectoryInfo(
        path: path ?? '/home/u/notes',
        reason: path == null
            ? 'the directory the app was opened from'
            : 'set in settings',
        setting: path,
      ));
      return true;
    };
    final keys = WebworkKeyController(
      provider: TomKdbxKeyProvider(),
      store: TomInMemoryKeyStore(),
    );
    final state = WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(
        keys: keys,
        backends: [TomMemoryStorage(TomMemoryRemote())],
        codecs: const [WebworkBundleDocumentCodec()],
      ),
      keys: keys,
      aiTrail: trail,
    );
    addTearDown(state.dispose);
    await tester.pumpWidget(MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(body: WebworkShell()),
      ),
    ));
    state.areaLayout.showPinned(TomPinnedAreaKind.configuration);
    await tester.pumpAndSettle();

    const aiTrail = WebworkConfigurationIds.aiTrail;
    await tester.runAsync(state.configuration.load);
    await tester.pumpAndSettle();
    final tile = w17.tileOf(aiTrail);
    await tester.dragUntilVisible(
      tile,
      find.byKey(const Key('webwork-settings-panel')),
      const Offset(0, -300),
    );
    expect(tile, findsOneWidget);
    expect(w17.isShown(state, aiTrail, 'directory'), isTrue);
    expect(
      w17.said(await w17.stateOf(tester, state, aiTrail)),
      'Trails are written to /home/u/notes (the directory the app was opened '
      'from).',
    );
    expect(w17.isStored(state, aiTrail, 'directory'), isFalse,
        reason: 'the default: nothing to restore');

    await w17.setSetting(tester, state, aiTrail, 'directory', '/q/demo');
    expect(applied, ['/q/demo']);
    expect(
      w17.said(await w17.stateOf(tester, state, aiTrail)),
      'Trails are written to /q/demo (set in settings).',
    );
    expect(w17.isStored(state, aiTrail, 'directory'), isTrue);

    await tester.runAsync(() async {
      await state.configuration.values
          .reset(w17.settingOf(aiTrail, 'directory'));
      await state.configuration.values.flushed();
    });
    await tester.pumpAndSettle();
    expect(applied, ['/q/demo', null]);
    expect(
      w17.said(await w17.stateOf(tester, state, aiTrail)),
      'Trails are written to /home/u/notes (the directory the app was opened '
      'from).',
    );
  });
}
