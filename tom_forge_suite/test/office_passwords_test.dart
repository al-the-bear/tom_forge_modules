// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// An extension's office password host reaches the LibreOfficeKit module the
/// suite builds itself (`composeForgeSuite` without `officeLokModule`, the
/// shipped path): the module's `passwords` are the suite's hosts, so the
/// office editor's prompt gets the extension's keeper and names its place.
///
/// - SOP-1: the suite-built module takes `ForgeSuite.officePasswords`, with
///   the hosts given to the composition first, the extension's after, and
///   the Tom Secrets Manager's host last;
/// - SOP-2: a file the extension keeps is named by its place, and its
///   password comes from it, is told whether it fitted and is remembered
///   there; a file it does not keep is named by no place and asks the user;
/// - SOP-3: `officeSecretsPasswords: false` leaves the secrets host out.
///
/// Composed on the real clock (`test`, not `testWidgets`): the built module
/// detects LibreOffice with short processes when it is activated.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_suite/forge_suite.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_forge_terminal/tom_forge_terminal.dart'
    show forgeTerminalComponents;

const _kept = 'file:///docs/plans.docx';
const _place = TomOfficePasswordPlace(
  headline: 'Budget plan',
  container: 'plans.webwork.kdbx',
);

/// A host that only gives passwords (Forge's own, e.g. a settings store).
class _Giver implements TomOfficePasswords {
  _Giver(this.passwords);

  final Map<String, String> passwords;

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => passwords[document];

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) {}
}

/// An extension's host that keeps the passwords of the files it holds.
class _Keeper implements TomOfficePasswords, TomOfficePasswordKeeper {
  final kept = <String, String>{_kept: 'secret'};
  final fitted = <(String, bool)>[];

  @override
  Future<String?> passwordFor(
    String document, {
    required bool toModify,
  }) async => kept[document];

  @override
  void passwordFitted(
    String document, {
    required bool toModify,
    required bool fitted,
  }) => this.fitted.add((document, fitted));

  @override
  TomOfficePasswordPlace? placeOf(String document) =>
      kept.containsKey(document) ? _place : null;

  @override
  Future<void> remember(
    String document, {
    required String password,
    required bool toModify,
  }) async => kept[document] = password;

  @override
  bool get offersAfterOpen => false;

  @override
  Future<void> neverFor(String document) async {}

  @override
  Future<void> saved(String document) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DefaultShellApi shell;
  late ForgeSuite suite;
  late _Giver forge;
  late _Keeper extension;

  setUp(() async {
    shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'office passwords',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
      // The app module opens a terminal when it is activated.
      components: forgeInScope('tom_forge_terminal', forgeTerminalComponents),
    );
    forge = _Giver({'file:///forge/report.xlsx': 'forge-pw'});
    extension = _Keeper();
    suite = await composeForgeSuite(
      shell: shell,
      workspaceRoot: '/',
      restoreApplications: false,
      modules: {ForgeSuiteModule.officeLok},
      officePasswords: ForgeOfficePasswordHosts([forge]),
      extensions: [
        ForgeSuiteExtension(officePasswords: (_) => [extension]),
      ],
    );
  });

  tearDown(() => shell.dispose());

  test('SOP-1: the suite-built office module takes the suite\'s hosts, the '
      'extension\'s after the composition\'s', () {
    final passwords = suite.officeLokModule.passwords;

    expect(passwords, same(suite.officePasswords));
    final hosts = suite.officePasswords.hosts;
    expect(hosts, hasLength(3));
    expect(hosts.take(2), [forge, extension]);
    expect(hosts.last, isA<TomSecretsOfficePasswords>());
  });

  test('SOP-2: the extension keeps its files: their place for the prompt, '
      'their password, and what is typed there', () async {
    final passwords = suite.officeLokModule.passwords!;
    final keeper = passwords as TomOfficePasswordKeeper;

    // The prompt names where the file is kept.
    expect(keeper.placeOf(_kept), _place);
    expect(keeper.placeOf('file:///elsewhere/memo.odt'), isNull);

    // The remembered password comes from the extension, which hears that it
    // fitted; Forge's own host still answers its files.
    expect(await passwords.passwordFor(_kept, toModify: false), 'secret');
    passwords.passwordFitted(_kept, toModify: false, fitted: true);
    expect(extension.fitted, [(_kept, true)]);
    expect(
      await passwords.passwordFor('file:///forge/report.xlsx', toModify: false),
      'forge-pw',
    );

    // A password typed in the prompt is remembered by the extension.
    await keeper.remember(_kept, password: 'new', toModify: false);
    expect(extension.kept[_kept], 'new');

    // Nobody has one for another file: the editor asks the user.
    expect(
      await passwords.passwordFor(
        'file:///elsewhere/memo.odt',
        toModify: false,
      ),
      isNull,
    );
  });

  test(
    'SOP-3: officeSecretsPasswords: false leaves the secrets host out',
    () async {
      final other = DefaultShellApi.withDefaults(
        fileSystemSeed: const {},
        appName: 'office passwords without secrets',
        navigatorKey: GlobalKey<NavigatorState>(),
        stateStore: ForgeMemoryStateStore(),
        components: forgeInScope('tom_forge_terminal', forgeTerminalComponents),
      );
      addTearDown(other.dispose);
      final without = await composeForgeSuite(
        shell: other,
        workspaceRoot: '/',
        restoreApplications: false,
        modules: {ForgeSuiteModule.officeLok},
        extensions: [
          ForgeSuiteExtension(officePasswords: (_) => [_Keeper()]),
        ],
        officeSecretsPasswords: false,
      );

      expect(
        without.officePasswords.hosts.whereType<TomSecretsOfficePasswords>(),
        isEmpty,
      );
      expect(without.officePasswords.hosts, hasLength(1));
    },
  );
}
