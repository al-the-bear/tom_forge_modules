/// woneqr15 — the formula backend (D34 §4.5), a tile of the Configuration
/// area (D4 §2.1).
///
/// The choice is diagnostic and per process: absent where the build offers no
/// second backend, recorded for the next start where it does, while the
/// running session keeps the backend it started with.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeSetting;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;

class _Choice implements WebworkFormulaBackendChoice {
  @override
  String active = 'native';

  @override
  String selected = 'native';

  bool recordable = true;

  @override
  Future<bool> select(String id) async {
    if (recordable) selected = id;
    return recordable;
  }
}

WebworkAppState _state({WebworkFormulaBackendChoice? choice}) {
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
    formulaBackend: choice,
  );
}

Widget _host(WebworkAppState state) => MaterialApp(
  home: WebworkAppScope(
    state: state,
    child: const Scaffold(
      body: SizedBox(
        width: 400,
        height: 1400,
        child: WebworkConfigurationPanel(),
      ),
    ),
  ),
);

/// The formula tile (D4 §2.1: one description, one tile).
final _tile = find.byKey(
  const ValueKey('forge.configuration.tile.webwork.formula/formula'),
);

ForgeSetting<Object> get _backend => webworkConfigurationDescriptions
    .singleWhere((d) => d.id == WebworkConfigurationIds.formula)
    .settings
    .singleWhere((setting) => setting.id == 'backend');

Future<void> _reveal(WidgetTester tester) async {
  for (var i = 0; i < 20 && _tile.evaluate().isEmpty; i++) {
    await tester.drag(
      find.byKey(const Key('webwork-settings-panel')),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('WONEQR15-U1: no choice offered, no tile', (tester) async {
    final state = _state();
    addTearDown(state.dispose);
    await tester.pumpWidget(_host(state));
    await tester.pumpAndSettle();
    expect(
      state.configuration.isAvailable(WebworkConfigurationIds.formula),
      isFalse,
    );
    await _reveal(tester);
    expect(_tile, findsNothing);
    expect(find.byKey(const Key('webwork-settings-panel')), findsOneWidget);
  });

  testWidgets('WONEQR15-U2: a choice is recorded for the next start', (
    tester,
  ) async {
    final choice = _Choice();
    final state = _state(choice: choice);
    addTearDown(state.dispose);
    await tester.pumpWidget(_host(state));
    await tester.runAsync(() => state.configuration.load());
    await tester.pumpAndSettle();
    await _reveal(tester);
    expect(_tile, findsOneWidget);
    expect(state.configuration.values.valueOf(_backend), 'native');

    await tester.runAsync(() async {
      await state.configuration.values.set(_backend, 'd4rt');
      await state.configuration.values.flushed();
    });
    await tester.pumpAndSettle();
    expect(choice.selected, 'd4rt');
    // The session keeps evaluating with what it started with, and says so.
    expect(choice.active, 'native');
    final said = w17.said(
      await w17.stateOf(tester, state, WebworkConfigurationIds.formula),
    );
    expect(said, contains('This session evaluates with Native (default).'));
    expect(
      said,
      contains('The next start evaluates with D4rt interpreter (diagnostic).'),
    );
  });
}
