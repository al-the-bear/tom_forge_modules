/// webwork 07_woneb12 — the file of a content editor's kind, a Webwork
/// document with a single section of that kind, in Webforge: Webwork's own
/// side of the content editors' Forge adapters (the user's choice (a); Forge
/// itself opens these documents once the format is shared, 07_woneb24 and
/// 07_woneb25).
///
/// - SD-1: the editor picker offers each kind's Webwork editor for content of
///   its body type;
/// - SD-2: a single-section document of each of rich text, spreadsheet,
///   board and contacts, opened through its choice, opens in its section's
///   own editor; an edit saved there is in the file when it is read again;
/// - SD-3: a document with more than one section opens as a whole;
/// - SD-4: a choice graded none is not offered, graded read the section
///   editor holds the document read-only.
/// - SD-5: the rich-text section in front is exported as Markdown through
///   the host's file actions; another kind in front offers no export.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A folder of its own under the workspace's `ztmp/`.
Directory _folder() {
  var dir = Directory.current;
  while (!Directory('${dir.path}/ztmp').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) fail('no ztmp above ${Directory.current}');
    dir = parent;
  }
  final folder = (Directory(
    '${dir.path}/ztmp/webwork_07_woneb12_single',
  )..createSync(recursive: true)).createTempSync('docs-');
  addTearDown(() => folder.deleteSync(recursive: true));
  return folder;
}

class _Hosted {
  _Hosted(this.shell, this.module, this.navigatorKey);

  final DefaultShellApi shell;
  final WebworkForgeModule module;
  final GlobalKey<NavigatorState> navigatorKey;

  WebworkAppState get app => module.app!;

  static _Hosted create(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'woneb12',
      navigatorKey: navigatorKey,
    );
    // Constructed in its package's scope, where hosts mount its texts and
    // grade its elements.
    final module = forgeInScope(
      'tom_webwork_forge',
      () => WebworkForgeModule(
        navigatorKey: navigatorKey,
        createApp: (hosting) => WebworkAppState(
          workspace: WebworkWorkspaceController(),
          lifecycle: WebworkLifecycleController(
            keys: hosting.keys,
            backends: const [TomLocalFileSystemStorage()],
            codecs: const [WebworkBundleDocumentCodec()],
          ),
          keys: hosting.keys,
        ),
      ),
    );
    module.activate(shell);
    (shell.modules as DefaultModuleRegistry).register(module);
    shell.applications.add(
      ForgeApplication(
        id: 'panels',
        title: 'Forge',
        layout: const PanelLayout(middlePanels: [MiddlePanelConfig()]),
      ),
      activate: true,
    );
    return _Hosted(shell, module, navigatorKey);
  }

  Widget widget() => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: webworkLightTheme(),
    navigatorKey: navigatorKey,
    home: ForgeShellScaffold(
      shell: shell,
      layoutController: shell.layout as DefaultLayoutController,
      systemState: shell.systemState as DefaultSystemState,
      statusBarController: shell.statusBar,
      notificationManager: shell.notifications as DefaultNotificationManager,
    ),
  );

  /// Writes a single-section document of [kind] (or one with a second
  /// section, [twoSections]) to [path].
  Future<String> write(
    String path,
    WebworkBodyKind kind, {
    bool twoSections = false,
  }) async {
    final document = app.lifecycle.newDocument(
      title: 'Kind ${kind.name}',
      rootId: 'root-${kind.name}',
      categories: const [],
      section: kind,
      sectionId: 'section-${kind.name}',
    );
    if (twoSections) {
      document.createSection(
        id: 'second-${kind.name}',
        type: WebworkBodyKind.md,
        headline: 'Second',
        parentId: document.rootId,
      );
    }
    await app.lifecycle.create(path, document);
    return path;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    module.deactivate();
    await tester.pump(const Duration(seconds: 1));
  }
}

const _kinds = WebworkForgeModule.singleSectionKinds;

/// Host actions that keep what Save as is given.
class _SavingActions implements WebworkShellActions, WebworkAttachmentActions {
  final saved = <WebworkAttachmentFile>[];

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async {
    saved.add(file);
    return '/exports/${file.name}';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ForgeKitEditorChoice> _choice(
  _Hosted hosted,
  String path,
  WebworkBodyKind kind,
) async {
  final choices = await hosted.shell.editorPicker.choicesFor(
    ForgeContentItem(Uri.file(path), contentType: kind.bodyType),
  );
  return choices.choices.firstWhere(
    (c) => c.id == WebworkForgeModule.singleSectionChoiceId(kind),
  );
}

void main() {
  testWidgets('SD-1: each kind\'s Webwork editor is offered for content of '
      'its body type [1229]', (tester) async {
    final hosted = _Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    for (final kind in _kinds) {
      final choices = (await tester.runAsync(
        () => hosted.shell.editorPicker.choicesFor(
          ForgeContentItem(
            Uri.parse('mem:/x.webwork.zip'),
            contentType: kind.bodyType,
          ),
        ),
      ))!;
      expect(
        choices.choices.map((c) => c.id),
        contains(WebworkForgeModule.singleSectionChoiceId(kind)),
        reason: kind.name,
      );
    }
    await hosted.close(tester);
  });

  testWidgets('SD-2: a single-section document of each kind opens in its '
      'section\'s editor; an edit saved there is in the file [1229]', (
    tester,
  ) async {
    final folder = _folder();
    final hosted = _Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    for (final kind in _kinds) {
      final path = (await tester.runAsync(
        () => hosted.write('${folder.path}/${kind.name}.webwork.zip', kind),
      ))!;
      final choice = (await tester.runAsync(
        () => _choice(hosted, path, kind),
      ))!;
      final editor = (await tester.runAsync(
        () => hosted.module.openSingleSection(Uri.file(path)),
      ))!;
      await tester.pumpAndSettle();
      expect(choice.contentTypes, [kind.bodyType]);
      expect(editor.sectionId, 'section-${kind.name}', reason: kind.name);
      expect(editor.tabEditor, isA<WebworkTabEditor>());

      final document = hosted.app.workspace.documentAt(path)!;
      document.updateHeadline('section-${kind.name}', 'Edited ${kind.name}');
      await tester.pump();
      expect(editor.isDirty.value, isTrue);
      await tester.runAsync(() async {
        expect(
          editor.executeAction(StandardEditingActions.saveActionId),
          isTrue,
        );
        for (var i = 0; i < 60 && document.dirty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();
      expect(document.dirty, isFalse, reason: 'saved: ${kind.name}');
      final again = (await tester.runAsync(
        () => hosted.app.lifecycle.open(path),
      ))!;
      expect(
        again.document.sections['section-${kind.name}']!.headline,
        'Edited ${kind.name}',
      );
    }
    await hosted.close(tester);
  });

  testWidgets('SD-3: a document with two sections opens as a whole [1229]', (
    tester,
  ) async {
    final folder = _folder();
    final hosted = _Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    final path = (await tester.runAsync(
      () => hosted.write(
        '${folder.path}/two.webwork.zip',
        WebworkBodyKind.spreadsheet,
        twoSections: true,
      ),
    ))!;
    final section = await tester.runAsync(
      () => hosted.module.openSingleSection(Uri.file(path)),
    );
    await tester.pumpAndSettle();
    expect(section, isNull);
    expect(hosted.module.openSectionEditors, isEmpty);
    expect(hosted.app.workspace.documentAt(path), isNotNull);
    await hosted.close(tester);
  });

  testWidgets('SD-4: graded none a kind\'s choice is withheld; graded read '
      'the document opens read-only [1229]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_forge.editors.webworkContactsEditor': TomAuthState.none,
        'tom_webwork_ui.editors.spreadsheetEditor': TomAuthState.read,
      },
      () async {
        final folder = _folder();
        final hosted = _Hosted.create(tester);
        await tester.pumpWidget(hosted.widget());
        final contacts = (await tester.runAsync(
          () => hosted.shell.editorPicker.choicesFor(
            ForgeContentItem(
              Uri.parse('mem:/x.webwork.zip'),
              contentType: WebworkBodyKind.contacts.bodyType,
            ),
          ),
        ))!;
        expect(
          contacts.choices.map((c) => c.id),
          isNot(contains('webwork.contacts')),
        );

        final path = (await tester.runAsync(
          () => hosted.write(
            '${folder.path}/sheet.webwork.zip',
            WebworkBodyKind.spreadsheet,
          ),
        ))!;
        await tester.runAsync(
          () => hosted.module.openSingleSection(Uri.file(path)),
        );
        await tester.pumpAndSettle();
        expect(hosted.app.isReadOnly(path), isTrue);
        await hosted.close(tester);
      },
    );
  });

  testWidgets('SD-5: the rich-text section in front is exported as Markdown '
      '[1229]', (tester) async {
    final folder = _folder();
    final hosted = _Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    final path = (await tester.runAsync(
      () => hosted.write(
        '${folder.path}/notes.webwork.zip',
        WebworkBodyKind.richtext,
      ),
    ))!;
    await tester.runAsync(
      () => hosted.module.openSingleSection(Uri.file(path)),
    );
    await tester.pumpAndSettle();
    final document = hosted.app.workspace.documentAt(path)!;
    document.updateContent('section-richtext', const {
      'blocks': [
        {
          'type': 'heading',
          'data': {
            'level': 1,
            'delta': [
              {'insert': 'Log'},
            ],
          },
        },
      ],
    });
    await tester.pumpAndSettle();
    final actions = _SavingActions();
    hosted.app.actions = actions;
    final export = hosted.module.exportMarkdownAction;
    expect(export.isEnabled(), isTrue);
    final where = await tester.runAsync(() => export.execute(const {}));
    expect(where, '/exports/Kind richtext.md');
    expect(actions.saved.single.mimeType, 'text/markdown');
    expect(utf8.decode(actions.saved.single.bytes), contains('# Log'));

    final sheet = (await tester.runAsync(
      () => hosted.write(
        '${folder.path}/stock.webwork.zip',
        WebworkBodyKind.spreadsheet,
      ),
    ))!;
    await tester.runAsync(
      () => hosted.module.openSingleSection(Uri.file(sheet)),
    );
    await tester.pumpAndSettle();
    expect(export.isEnabled(), isFalse, reason: 'a sheet is in front');
    await hosted.close(tester);
  });
}
