/// WONEQR54-8 — D28 §10: before a target is enabled for a plaintext bundle,
/// the sync settings say that anyone who can read the repository can read it.
///
/// Sync encrypts nothing (D-D28-8): a bundle on a remote is exactly as private
/// as the remote. The sync targets' field says it as advice under its add
/// field while a plaintext locator is typed (`ForgeSetting.advisor`,
/// `webwork.sync.plaintextTarget`), before the target is added. It is said
/// for the bundle forms and **not** for a `.webwork.kdbx` container, whose
/// stored bytes are ciphertext and about which the sentence would be false,
/// nor for a prefix that names no document form. The tile's state line no
/// longer carries it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;
import 'woneprp12_sync_widgets_test.dart' as w12;

const _folder = 'github:acme/docs/notes.webwork';
const _zip = 'github:acme/docs/archive.webwork.zip';
const _vault = 'github:acme/docs/vault.webwork.kdbx';
const _statement = 'anyone who can read the repository can read it';
const _sync = WebworkConfigurationIds.sync;

Finder _targetsEntry() => find.byKey(
  ValueKey(
    'forge.configuration.setting.'
    '${forgeSettingEntryKey(w17.settingOf(_sync, 'targets'))}',
  ),
);

/// The targets' add field: the text field of the targets' entry.
Finder _addField() => find
    .descendant(of: _targetsEntry(), matching: find.byType(TextField))
    .first;

/// The advice under the targets' field.
Finder _advice() =>
    find.byKey(const ValueKey('forge.configuration.advice.targets'));

void main() {
  testWidgets(
    'WONEQR54-8-A: a plaintext locator typed into the targets\' add field is '
    'advised against under the field; a KDBX locator or a prefix is not; '
    'nothing is added [1229]',
    (tester) async {
      final state = w12.buildState();
      addTearDown(state.dispose);
      await w17.pumpTile(tester, state, _sync);
      await tester.ensureVisible(_addField());
      await tester.pumpAndSettle();
      expect(_advice(), findsNothing);

      for (final locator in const [_folder, _zip]) {
        await tester.enterText(_addField(), locator);
        await tester.pump();
        expect(_advice(), findsOneWidget, reason: locator);
        expect(
          find.descendant(
            of: _advice(),
            matching: find.textContaining('$locator is a plaintext bundle'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _advice(),
            matching: find.textContaining(_statement),
          ),
          findsOneWidget,
        );
      }

      for (final locator in const [_vault, 'github:acme/docs/', '']) {
        await tester.enterText(_addField(), locator);
        await tester.pump();
        expect(_advice(), findsNothing, reason: 'not advised: "$locator"');
      }
      expect(state.sync.settings.targets, isEmpty, reason: 'only typed');
    },
  );

  testWidgets(
    'WONEQR54-8-B: the state line does not say it, for an open plaintext '
    'document or an enabled plaintext target [1229]',
    (tester) async {
      final state = w12.buildState(persistSettings: (_) async => true);
      addTearDown(state.dispose);
      for (final locator in const [_folder, _zip, _vault]) {
        state.workspace.openDocument(w12.opened(locator));
      }
      await w17.pumpTile(tester, state, _sync);
      await w17.setSetting(tester, state, _sync, 'targets', [_vault, _folder]);
      expect(state.sync.settings.targets, {_vault, _folder});
      expect(
        w17.said(await w17.stateOf(tester, state, _sync)),
        isNot(contains(_statement)),
      );
    },
  );

  test('WONEQR54-8-C: the classification behind the advice — bundle forms '
      'yes, KDBX and bare prefixes no [1005]', () {
    expect(webworkIsPlaintextSyncTarget(_folder), isTrue);
    expect(webworkIsPlaintextSyncTarget(_zip), isTrue);
    expect(webworkIsPlaintextSyncTarget('/home/me/docs/plan.webwork'), isTrue);
    expect(webworkIsPlaintextSyncTarget(_vault), isFalse);
    expect(webworkIsPlaintextSyncTarget('github:acme/docs/'), isFalse);
    expect(webworkIsPlaintextSyncTarget(''), isFalse);
  });
}
