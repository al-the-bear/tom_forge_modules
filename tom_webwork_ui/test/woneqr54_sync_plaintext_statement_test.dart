/// WONEQR54-8 — D28 §10: before a target is enabled for a plaintext bundle,
/// the sync settings say that anyone who can read the repository can read it.
///
/// Sync encrypts nothing (D-D28-8): a bundle on a remote is exactly as private
/// as the remote. The sync tile's state line says it before any plaintext
/// bundle is enabled, and then for every open plaintext document that syncs
/// and every plaintext target. It is said for
/// the bundle forms and **not** for a `.webwork.kdbx` container, whose stored
/// bytes are ciphertext and about which the sentence would be false.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;
import 'woneprp12_sync_widgets_test.dart' as w12;

const _folder = 'github:acme/docs/notes.webwork';
const _zip = 'github:acme/docs/archive.webwork.zip';
const _vault = 'github:acme/docs/vault.webwork.kdbx';
const _statement = 'anyone who can read the repository can read it';
const _sync = WebworkConfigurationIds.sync;

void main() {
  testWidgets(
    'WONEQR54-8-A: each open plaintext bundle that syncs is named in the '
    'state line; the KDBX container is not [1005]',
    (tester) async {
      final state = w12.buildState();
      addTearDown(state.dispose);
      for (final locator in const [_folder, _zip, _vault]) {
        state.workspace.openDocument(w12.opened(locator));
      }
      await w17.pumpTile(tester, state, _sync);

      final lines = w17.said(await w17.stateOf(tester, state, _sync));
      for (final locator in const [_folder, _zip]) {
        expect(lines, contains('$locator: plaintext bundle, $_statement'));
      }
      expect(lines, isNot(contains(_vault)));
      expect(
        RegExp(_statement).allMatches(lines),
        hasLength(2),
        reason: 'once per plaintext document, and never for the vault',
      );
    },
  );

  testWidgets(
    'WONEQR54-8-B: the state line says it before a target is added; a '
    'plaintext target is named once enabled, a KDBX target or a prefix '
    'never [1005]',
    (tester) async {
      final written = <WebworkSyncSettings>[];
      final state = w12.buildState(
        persistSettings: (settings) async {
          written.add(settings);
          return true;
        },
      );
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _sync);
      expect(
        find.textContaining(_statement),
        findsOneWidget,
        reason: 'the help under the targets field, before any target',
      );

      await w17.setSetting(tester, state, _sync, 'targets', [
        _vault,
        'github:acme/docs/',
      ]);
      expect(
        w17.said(await w17.stateOf(tester, state, _sync)),
        isNot(contains('plaintext bundle, $_statement')),
        reason: 'ciphertext, and a prefix that names no document form',
      );

      await w17.setSetting(tester, state, _sync, 'targets', [_vault, _folder]);
      expect(state.sync.settings.targets, {_vault, _folder});
      expect(written.last.targets, {_vault, _folder});
      expect(
        w17.said(await w17.stateOf(tester, state, _sync)),
        contains('$_folder: plaintext bundle, $_statement'),
      );
    },
  );

  test('WONEQR54-8-C: the classification behind both — bundle forms yes, KDBX '
      'and bare prefixes no [1005]', () {
    expect(webworkIsPlaintextSyncTarget(_folder), isTrue);
    expect(webworkIsPlaintextSyncTarget(_zip), isTrue);
    expect(webworkIsPlaintextSyncTarget('/home/me/docs/plan.webwork'), isTrue);
    expect(webworkIsPlaintextSyncTarget(_vault), isFalse);
    expect(webworkIsPlaintextSyncTarget('github:acme/docs/'), isFalse);
    expect(webworkIsPlaintextSyncTarget(''), isFalse);
  });
}
