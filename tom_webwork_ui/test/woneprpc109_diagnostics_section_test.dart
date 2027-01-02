/// woneprpc109 — the Configuration area's Log tile.
///
/// D3 §7.1 makes the log device-local and puts its location in device settings,
/// which means the one thing a user needs from the shell is to be told where it
/// is. The location is a pointer in the tile's state line, not a form field:
/// a D3 §1.2 group is what a tile edits and the log's location is not one. (The
/// level beside it is the one thing the tile sets — woneprpd148.)
///
/// The property worth a frame is **absence**. A build that keeps no log — the
/// browser, which has no rolling file to have — must show nothing at all,
/// because a tile offering to reveal a file that cannot exist is worse than
/// no tile.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;

class _Log implements WebworkDiagnosticsLog {
  _Log(this.path, {this.failure});

  @override
  String path;

  @override
  String? failure;

  int reveals = 0;

  @override
  Future<void> reveal() async => reveals++;

  @override
  TomDiagnosticLevel level = TomDiagnosticLevel.info;

  /// What [setLevel] answers: whether the device file was written.
  bool recordable = true;

  @override
  Future<bool> setLevel(TomDiagnosticLevel level) async {
    this.level = level;
    return recordable;
  }
}

WebworkAppState _state({WebworkDiagnosticsLog? log}) {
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
    diagnosticsLog: log,
  );
}

const _logs = WebworkConfigurationIds.logs;

void main() {
  testWidgets('WONEPRPC109-S1: no log bound, no tile [0923]', (tester) async {
    final state = _state();
    addTearDown(state.dispose);
    expect(state.configuration.isAvailable(_logs), isFalse);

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
    expect(w17.tileOf(_logs), findsNothing);
    // ...and the panel's tiles are built, so the absence above is evidence.
    expect(w17.tileOf(WebworkConfigurationIds.preferences), findsOneWidget);
  });

  testWidgets('WONEPRPC109-S2: a log bound shows where it is and reveals it '
      '[0923]', (tester) async {
    final log = _Log('/tmp/x/logs/webwork.log');
    final state = _state(log: log);
    addTearDown(state.dispose);
    expect(state.configuration.isAvailable(_logs), isTrue);
    await w17.pumpTile(tester, state, _logs);

    final status = await w17.stateOf(tester, state, _logs);
    expect(status.level, ForgeStatusLevel.ok);
    expect(w17.said(status), 'Logging to /tmp/x/logs/webwork.log.');
    expect(find.text('Logging to /tmp/x/logs/webwork.log.'), findsOneWidget);

    await w17.runAction(tester, state, _logs, 'reveal', 'webwork.logs.reveal');
    expect(log.reveals, 1);
  });

  testWidgets('WONEPRPC109-S3: a stopped log says so, and stays visible '
      '[0923]', (tester) async {
    // Distinct from being absent: a build that keeps no log and a build whose
    // log has failed are different facts, and only the second is actionable.
    final log = _Log(
      '/tmp/x/logs/webwork.log',
      failure: 'No space left on device',
    );
    final state = _state(log: log);
    addTearDown(state.dispose);
    expect(state.configuration.isAvailable(_logs), isTrue);
    await w17.pumpTile(tester, state, _logs);

    final status = await w17.stateOf(tester, state, _logs);
    expect(status.level, ForgeStatusLevel.error);
    expect(w17.said(status), 'Logging stopped: No space left on device');
  });

  testWidgets(
    'WONEPRPD148-U1: the tile shows info by default and sets debug [1001]',
    (tester) async {
      final log = _Log('/tmp/x/logs/webwork.log');
      final state = _state(log: log);
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _logs);

      expect(w17.valueOf(state, _logs, 'level'), 'info');
      expect(find.text('Operations (default)'), findsOneWidget);
      expect(w17.isStored(state, _logs, 'level'), isFalse);

      await w17.setSetting(tester, state, _logs, 'level', 'debug');
      await tester.pumpAndSettle();

      expect(log.level, TomDiagnosticLevel.debug);
      expect(w17.valueOf(state, _logs, 'level'), 'debug');
      expect(find.text('Everything, for troubleshooting'), findsOneWidget);
      expect(
        w17.said(await w17.stateOf(tester, state, _logs)),
        isNot(contains('not saved')),
      );
    },
  );

  testWidgets(
    'WONEPRPD148-U2: a level that could not be recorded is applied and '
    'says so [1001]',
    (tester) async {
      final log = _Log('/tmp/x/logs/webwork.log')..recordable = false;
      final state = _state(log: log);
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _logs);

      await w17.setSetting(tester, state, _logs, 'level', 'warn');

      expect(log.level, TomDiagnosticLevel.warn);
      expect(
        w17.said(await w17.stateOf(tester, state, _logs)),
        contains('Applied, but not saved'),
      );
    },
  );
}
