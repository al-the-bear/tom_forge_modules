/// The website editor's texts and grades in the scope it is constructed in
/// (the workspace guidelines i18n.md section 7 and ui_authorization.md
/// section 3): the module, its views, its configuration editor and its
/// settings read the package's words under `tom_website_editor`, the core's
/// messages below it, and the configuration editor is graded there.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart'
    show DefaultModuleRegistry, DefaultShellApi, DefaultSystemState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_website_editor/tom_website_editor.dart';

/// The scope an application mounts the package under.
const _scope = 'tom_website_editor';

const _config = '''
version: 1
defaults:
  shell: ["bash", "-lc"]
websites:
  - id: ef
    paths:
      websiteRoot: "/site"
    cwd: "{websiteRoot}"
    commands:
      build: "jaspr build {nope}"
''';

class _NoRunner implements WebsiteProcessRunner {
  @override
  WebsiteProcessHandle start(WebsiteCommandSpec spec) =>
      throw StateError('nothing may run');
}

void main() {
  late DefaultShellApi shell;
  late WebsiteEditorModule module;

  setUp(() async {
    shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {'/tom.website-editor.yaml': _config},
      appName: 'Test',
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    (shell.systemState as DefaultSystemState).setWorkspaceRootPath('/');
    // Constructed in its package's scope, activated outside it, as a host
    // does.
    module = runInScopePath(
      _scope,
      () => WebsiteEditorModule(runner: _NoRunner()),
    );
    module.activate(shell);
    (shell.modules as DefaultModuleRegistry).register(module);
    await module.controller!.load();
  });

  tearDown(() {
    module.deactivate();
    shell.dispose();
  });

  test('the module and its views read the package\'s words in its scope', () {
    expect(module.textScope.path, _scope);
    expect(module.displayName, 'Website Editor');
    final config = module.editors.single as WebsiteConfigEditor;
    expect(config.textScope.path, _scope);
    expect(config.schemaLabel, 'Website Editor Config');
    expect(module.controlView!.textScope.path, _scope);
    expect(module.previewView!.textScope.path, _scope);
    expect(module.contentView!.textScope.path, _scope);
    expect(module.structureView!.textScope.path, _scope);
  });

  test('a message of the core is read below the editor\'s scope', () async {
    final control = module.controlController!;
    await control.runCommand('build');
    final failure = control.log.last;
    expect(
      control.messageOf(failure),
      'Cannot run "build": unknown placeholder "nope"',
    );
  });

  test(
    'the settings page\'s status counts the websites in the package\'s words',
    () {
      final status = WebsiteEditorConfiguration.statusOf(
        module.controller,
        module.textScope,
      );
      expect(
        status.message?.key,
        'configuration.status.registeredMessage.text',
      );
      expect(module.textScope.resolve(status.message!), '1 website registered');
    },
  );

  testWidgets('the configuration editor is graded in the module\'s scope', (
    tester,
  ) async {
    final config = module.editors.single as WebsiteConfigEditor;
    Future<void> pump() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: config.buildMain)),
      ),
    );
    await withAuthGrades(
      const {'$_scope.editors.websiteConfigEditor': TomAuthState.none},
      () async {
        await pump();
        expect(find.byType(Scaffold), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(Scaffold),
            matching: find.byType(EditableText),
          ),
          findsNothing,
        );
      },
    );
    await withAuthGrades(
      const {'$_scope.editors.websiteConfigEditor': TomAuthState.disabled},
      () async {
        await pump();
        expect(find.text(forgeNotPermittedTooltip()), findsOneWidget);
      },
    );
  });
}
