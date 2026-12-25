// The terminal module tells an application where its terminals go: the
// panel shell makes its terminal tab from the contributed placement.

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;
import 'package:tom_forge_core/tom_forge_core.dart'
    show
        ForgeOutputChannel,
        ForgeTerminal,
        ForgeTerminalManager,
        OutputMessageType;
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_forge_terminal/tom_forge_terminal.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The scope an application mounts the package under.
const _scope = 'tom_forge_terminal';

void main() {
  test('the module contributes the terminals\' placement, from which the '
      'shell makes its terminal tab', () {
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'Terminal module',
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    expect(forgeTerminalSectionsHint(shell.modules), isNull);
    expect(forgeContributedTerminalTab(shell.modules), isNull);

    // In the package's scope, as an application mounts it.
    shell.registerModule(runInScopePath(_scope, forgeTerminalModule));
    expect(
      forgeTerminalSectionsHint(shell.modules),
      same(forgeTerminalViewPlacement),
    );
    final tab = forgeContributedTerminalTab(shell.modules)!;
    expect(tab.title, 'Terminal');
    expect(tab.icon, Icons.code);
    expect(tab.terminalSections, isTrue);
    expect(tab.sections, isEmpty);
    tab.sections.add(_NoView());
    expect(tab.sections, hasLength(1));
    expect(shell.modules.get<ForgeTerminalModule>().displayName, 'Terminal');
  });

  group('the components', () {
    late ForgeShellComponents components;
    late ForgeTerminalManager manager;
    late ForgeTerminal terminal;

    setUp(() {
      components = runInScopePath(_scope, forgeTerminalComponents);
      manager = components.terminalManager!(TomMemoryFileSystem());
      terminal = manager.create();
    });
    tearDown(() => terminal.dispose());

    test('name the terminals and word their actions in the package\'s '
        'words', () {
      expect(terminal.name, 'Terminal 1');
      final view = components.terminalView!(terminal);
      expect(
        [for (final action in view.headerActions) action.label],
        ['Clear Terminal', 'Kill Terminal'],
      );
    });

    test('write their lines to the output channel in the package\'s '
        'words', () {
      final channel = _Channel();
      final named = manager.create(name: 'build', outputChannel: channel);
      named.close();
      expect(channel.lines.first, startsWith('New terminal opened using '));
      expect(channel.lines.last, 'Terminal closed');
    });

    test('grade the view\'s actions in the scope they were made in: none '
        'is not listed, disabled and read are listed but not run', () {
      final view = components.terminalView!(terminal);
      final [clear, kill] = view.headerActions;
      withAuthGrades(
        const {
          '$_scope.actions.clearTerminalAction': TomAuthState.none,
          '$_scope.actions.killTerminalAction': TomAuthState.disabled,
        },
        () {
          expect(forgeActionListed(clear), isFalse);
          expect(forgeActionListed(kill), isTrue);
          expect(forgeActionPermitted(kill), isFalse);
        },
      );
      withAuthGrades(
        const {'$_scope.actions.killTerminalAction': TomAuthState.read},
        () {
          expect(forgeActionListed(kill), isTrue);
          expect(forgeActionPermitted(kill), isFalse);
          expect(forgeActionPermitted(clear), isTrue);
        },
      );
    });
  });
}

/// Collects the lines a terminal writes to its output channel.
class _Channel implements ForgeOutputChannel {
  final lines = <String>[];

  @override
  void appendLine(
    String line, {
    OutputMessageType type = OutputMessageType.info,
  }) => lines.add(line);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Stands for a terminal's section: the tab's sections are growable.
class _NoView extends ForgeView {
  @override
  ValueListenable<String> get title => ValueNotifier('t');

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.code;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => const SizedBox();

  @override
  Widget buildCopy(BuildContext context) => const SizedBox();
}
