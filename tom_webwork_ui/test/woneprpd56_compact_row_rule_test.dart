/// WONEPRPD56 — the D4 §3.1 reduced phone row, held to its rule.
///
/// A button leaves the row when the phone offers the same action somewhere
/// anchored. The Explorer's long-press menu is; the D4 §3.2 overlay cluster,
/// which the user drags to any corner, is not.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeActionBar;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

Future<void> pumpBar(WidgetTester tester, {required bool compact}) async {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final state = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
  );
  addTearDown(state.dispose);
  await tester.pumpWidget(MaterialApp(
    home: WebworkAppScope(
      state: state,
      child: Scaffold(
        body: SafeArea(
          child: compact
              ? const WebworkPhoneActionRow()
              : Builder(
                  builder: (context) => ForgeActionBar(
                    groups: webworkIconBarGroups(WebworkAppState.of(context)),
                    scrolls: true,
                  ),
                ),
        ),
      ),
    ),
  ));
}

/// The kit action behind each of the row's buttons.
const _ids = {
  'new': 'webwork.newDocument',
  'open': 'webwork.openDocument',
  'save': 'webwork.save',
  'undo': 'forge.edit.undo',
  'redo': 'forge.edit.redo',
  'print': 'webwork.print',
  'copy-formatted': 'webwork.copyFormatted',
};

bool has(String id) => find
    .byKey(
      id == 'overflow'
          ? const Key('webwork-action-overflow')
          : Key('forge.actionBar.${_ids[id]}'),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  testWidgets(
      'WONEPRPD56-1: the reduced row keeps every action whose only other '
      'phone affordance is the draggable cluster [0929]', (tester) async {
    await pumpBar(tester, compact: true);
    expect(has('new'), isTrue,
        reason: 'create-document is otherwise only in the D4 §3.2 cluster');
    expect(has('save'), isTrue,
        reason: 'save is otherwise only in the D4 §3.2 cluster, and D4 §3.1 lists '
            'it');
    expect(has('open'), isTrue, reason: 'it has no second affordance at all');
    expect(has('undo'), isTrue);
    expect(has('redo'), isTrue);
    expect(has('overflow'), isTrue);
  });

  testWidgets(
      'WONEPRPD56-2: the actions the Explorer menu carries leave the reduced '
      'row [0929]', (tester) async {
    await pumpBar(tester, compact: true);
    expect(has('print'), isFalse);
    expect(has('copy-formatted'), isFalse);
  });

  testWidgets('WONEPRPD56-3: the full row has them all [0929]',
      (tester) async {
    await pumpBar(tester, compact: false);
    for (final id in ['new', 'open', 'save', 'undo', 'redo', 'print',
        'copy-formatted']) {
      expect(has(id), isTrue, reason: id);
    }
    expect(has('overflow'), isFalse);
  });

  test(
      'WONEPRPD56-4: the file states the rule once and no comment claims a '
      'button is the only one with a second affordance [0929]', () {
    final source = File('lib/src/shell/icon_bar.dart').readAsStringSync();
    expect(source, isNot(contains('the only button here')));
    expect('anchored'.allMatches(source).length, greaterThanOrEqualTo(3));
    expect(source, isNot(contains('a button leaves this row when it has a\n')),
        reason: 'the unqualified criterion, which Save contradicted');
  });
}
