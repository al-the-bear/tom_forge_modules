/// webwork 05d_woneb7 — `WebworkForgeModule` in Forge's words and grades
/// (the workspace guidelines `i18n.md` and `ui_authorization.md`).
///
/// The module is constructed in its package's scope, `tom_webwork_forge`, as
/// Webforge constructs it, over a real Forge shell. Its actions, views, status
/// item, settings panel and editors read their words from
/// `lib/resources/tom_webwork_forge_en.json` there, and are graded there by
/// the elements `lib/resources/tom_webwork_forge_auth.json` declares.
@Timeout(Duration(minutes: 2))
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart'
    show withAuthGrades;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _scope = 'tom_webwork_forge';
const _idRoot = 'b7000000-0000-4000-8000-000000000001';

WebworkDocument _doc() => WebworkDocument.of(
  rootId: _idRoot,
  sections: [
    WebworkSection(
      id: _idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
    ),
  ],
);

/// A Forge shell with the module constructed in its package's scope,
/// registered and activated.
({DefaultShellApi shell, WebworkForgeModule module}) _shell() {
  final shell = DefaultShellApi.withDefaults(
    fileSystemSeed: const {},
    appName: 'forge',
    navigatorKey: GlobalKey<NavigatorState>(),
  );
  final module = forgeInScope(_scope, WebworkForgeModule.new);
  (shell.modules as DefaultModuleRegistry).register(module);
  module.activate(shell);
  return (shell: shell, module: module);
}

WebworkOpenDocument _open(String name) =>
    WebworkOpenDocument(locator: '/tmp/woneb7/$name', document: _doc());

void main() {
  group('WONEB7 the module in its words', () {
    test('WONEB7-1: the module, its actions, views, status item and settings '
        'panel read their words under the package\'s scope', () {
      final h = _shell();
      addTearDown(h.module.deactivate);
      final module = h.module;
      expect(module.textScope.path, _scope);
      expect(module.displayName, 'Webwork');
      final labels = {for (final a in module.actions) a.id: a.label};
      expect(labels['webwork.extract'], 'Extract to section');
      expect(labels['webwork.openDocument'], 'Open document');
      expect(labels['webwork.print'], 'Print or export');
      expect(labels['webwork.format.bold'], 'Bold');
      expect(labels['webwork.format.heading2'], 'Heading 2');
      expect(
        labels.values.where((label) => label.contains('Action.label')),
        isEmpty,
        reason: 'every action has its title in the resource file',
      );
      expect(
        [for (final view in module.views) view.title.value],
        [
          'Webwork Explorer',
          'Webwork Search',
          'Webwork Outline',
          'Webwork Categories',
          'Webwork Boards',
          'Webwork AI Trail',
          'Webwork Collaboration',
        ],
      );
      expect(
        module.statusBarItems.first.tooltip,
        'The active Webwork document',
      );
      expect(module.configPanels.single.title, 'Webwork');
      // The action's element is its title's, under tom_webwork_ui's scope,
      // the package that declares the action table.
      expect(
        module.sharedAction('webwork.extract').authPath,
        'actions.extractAction',
      );
    });

    test('WONEB7-2: every action the table, the host and the formatting '
        'group offer has a title', () {
      for (final id in [
        for (final action in webworkActions) action.id,
        for (final action in webworkHostActions)
          if (action.hosts.contains(WebworkActionHost.forge)) action.id,
        for (final action in webworkFormattingActions) action.id,
      ]) {
        expect(() => webworkActionTitle(id), returnsNormally, reason: id);
      }
    });
  });

  group('WONEB7 the module\'s grades', () {
    test('WONEB7-3: an action graded none is not listed and does not run; '
        'disabled is listed greyed out with the not-permitted tooltip and '
        'does not run', () {
      final h = _shell();
      addTearDown(h.module.deactivate);
      final shell = h.shell;
      // An action that runs without an editor: opening a document.
      final open = h.module.openDocumentAction;
      expect(shell.isActionEnabled(open.id), isTrue);
      withAuthGrades(
        const {'tom_webwork_ui.actions.openDocumentAction': TomAuthState.none},
        () {
          final state = ForgeActionState.of(shell, open.id)!;
          expect(forgeActionListed(open), isFalse);
          expect(state.visible, isFalse, reason: 'gone from the menus');
          expect(shell.isActionEnabled(open.id), isFalse);
          expect(
            shell.executeAction(open.id),
            isFalse,
            reason: 'its shortcut runs through executeAction and does nothing',
          );
        },
      );
      withAuthGrades(
        const {'tom_webwork_ui.actions.openDocumentAction': TomAuthState.disabled},
        () {
          final state = ForgeActionState.of(shell, open.id)!;
          expect(forgeActionListed(open), isTrue);
          expect(state.visible, isTrue);
          expect(state.enabled, isFalse);
          expect(
            state.notPermitted,
            isTrue,
            reason: 'drawn greyed out with forgeNotPermittedTooltip()',
          );
          expect(forgeNotPermittedTooltip(), isNotEmpty);
          expect(shell.executeAction(open.id), isFalse);
        },
      );
      // A structure action (tagged edit) is graded the same way.
      final extract = h.module.sharedAction(webworkExtractId);
      withAuthGrades(
        const {'tom_webwork_ui.actions.extractAction': TomAuthState.read},
        () {
          expect(forgeActionListed(extract), isTrue);
          expect(forgeActionPermitted(extract), isFalse);
        },
      );
    });

    test('WONEB7-4: a view graded none draws nothing, disabled the '
        'not-permitted text', () {
      final h = _shell();
      addTearDown(h.module.deactivate);
      final explorer = h.module.views.first;
      withAuthGrades(
        const {'$_scope.views.explorerView': TomAuthState.none},
        () {
          expect(forgeViewAuth(explorer), TomAuthState.none);
        },
      );
      withAuthGrades(
        const {'$_scope.views.searchView': TomAuthState.disabled},
        () {
          expect(forgeViewAuth(h.module.views[1]), TomAuthState.disabled);
          expect(forgeViewAuth(explorer), TomAuthState.full);
        },
      );
    });

    testWidgets('WONEB7-5: the views draw at their grade', (tester) async {
      final h = _shell();
      addTearDown(h.module.deactivate);
      final explorer = h.module.views.first;
      Future<void> pump() => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: explorer.buildMain)),
        ),
      );
      await withAuthGrades(
        const {'$_scope.views.explorerView': TomAuthState.none},
        () async {
          await pump();
          expect(find.text('No Webwork document is open.'), findsNothing);
        },
      );
      await withAuthGrades(
        const {'$_scope.views.explorerView': TomAuthState.disabled},
        () async {
          await pump();
          expect(find.text(forgeNotPermittedTooltip()), findsOneWidget);
        },
      );
      await pump();
      expect(find.text('No Webwork document is open.'), findsOneWidget);
    });

    test('WONEB7-6: the settings panel graded none is not contributed', () {
      final h = _shell();
      addTearDown(h.module.deactivate);
      withAuthGrades(const {
        '$_scope.configuration.webworkPanel': TomAuthState.none,
      }, () => expect(h.module.configPanels, isEmpty));
      expect(h.module.configPanels, hasLength(1));
    });

    test('WONEB7-7: a document editor graded read opens read-only; none is '
        'refused with the not-permitted message', () {
      final h = _shell();
      addTearDown(h.module.deactivate);
      withAuthGrades(
        const {'$_scope.editors.webworkEditor': TomAuthState.read},
        () {
          final editor = h.module.hostOpened(_open('read.webwork.zip'))!;
          expect(editor.authorizationReadOnly.value, isTrue);
          expect(editor.capabilities.isReadOnly, isTrue);
          expect(h.shell.systemState.openEditors, contains(editor));
        },
      );
      withAuthGrades(
        const {'$_scope.editors.webworkEditor': TomAuthState.none},
        () {
          final editor = h.module.hostOpened(_open('none.webwork.zip'));
          expect(
            h.shell.systemState.openEditors.whereType<ForgeWebworkEditor>().map(
              (e) => e.documentLocator,
            ),
            isNot(contains('/tmp/woneb7/none.webwork.zip')),
            reason: 'the shell refused the tab',
          );
          expect(editor?.authorizationReadOnly.value ?? false, isFalse);
        },
      );
      final full = h.module.hostOpened(_open('full.webwork.zip'))!;
      expect(full.authorizationReadOnly.value, isFalse);
    });
  });
}
