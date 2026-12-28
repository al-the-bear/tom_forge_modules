/// 07_woneb15 — Webforge: a Webwork document's office and PDF file sections
/// (D1 §7.13) in Forge's editors (WF-1, WF-2; one office editor type in
/// Webforge).
///
/// The module contributes the session's file systems to Forge
/// (`ForgeFileSystemsExtra`), and the session asks Forge's shell for a file
/// section's editors, so Forge's LibreOfficeKit and PDFium modules — here on
/// their fakes: a scripted LibreOffice helper, a fake PDFium engine — open
/// it through their storage hook on a working copy, and a save writes it
/// back into its section; the document's Save takes it to its tier, here a
/// `github:` repository on the fake server.
///
/// - OFFICE-1: a `.docx` file section's editors are Forge's, LibreOfficeKit
///   the default; *Open* from the Webwork application shows the editor
///   inside it, in a Webwork Documents pane (07_woneb21), the application
///   staying in front; closing the pane closes Forge's editor;
/// - OFFICE-4: Forge closing the editor takes it out of the Webwork pane;
/// - OFFICE-2: the editor works on a working copy of the section's file; its
///   save writes the section (one undo step) and the document's Save commits
///   it to the repository;
/// - OFFICE-3: a `.pdf` file section opens in Forge's PDFium editor through
///   the section's file system.
///
/// **Deadline.** The settings container runs a key derivation.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/github.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_file_session/io.dart' show tomDocumentStorageOf;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_forge_office_lok_testing/tom_forge_office_lok_testing.dart';
import 'package:tom_forge_pdf_pdfium/tom_forge_pdf_pdfium.dart';
import 'package:tom_forge_pdf_pdfium_testing/tom_forge_pdf_pdfium_testing.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_github_api/testing.dart';
import 'package:tom_github_api/tom_github_api.dart';
import 'package:tom_office_editor/testing.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_pdf_editor/testing.dart';
import 'package:tom_test_support/roots.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_desktop/tom_webwork_desktop.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _idRoot = 'e0f10000-0000-4000-8000-000000000001';
const _idLetter = 'e0f10000-0000-4000-8000-000000000002';
const _idScan = 'e0f10000-0000-4000-8000-000000000003';
const _slug = 'acme/office';
const _locator = 'github:$_slug/notes/office.webwork.zip';

GitHubApiClient _client(FakeGitHubServer server) => GitHubApiClient(
  token: 'test-token',
  httpClient: server.client,
  baseUrl: FakeGitHubServer.baseUrl,
  retryPolicy: GitHubRetryPolicy.none,
  minMutativeInterval: Duration.zero,
);

WebworkDocumentStore _store(FakeGitHubServer server) => WebworkDocumentStore(
  backends: [TomGitHubStorage.withClient(_client(server))],
  codecs: const [WebworkBundleDocumentCodec()],
);

/// A fake server holding a document with a `.docx` and a `.pdf` section.
Future<FakeGitHubServer> _seeded() async {
  final server = FakeGitHubServer()..repo(_slug);
  final document = WebworkDocument.of(
    rootId: _idRoot,
    sections: [
      WebworkSection(
        id: _idRoot,
        headline: 'Office',
        type: WebworkBodyKind.container,
      ),
    ],
  );
  webworkAddFileSection(
    document,
    id: _idLetter,
    fileName: 'letter.docx',
    bytes: Uint8List.fromList(utf8.encode('doc')),
    parentId: _idRoot,
  );
  webworkAddFileSection(
    document,
    id: _idScan,
    fileName: 'scan.pdf',
    bytes: Uint8List.fromList(utf8.encode('%PDF')),
    parentId: _idRoot,
  );
  await _store(server)
      .save(WebworkOpenDocument(locator: _locator, document: document));
  return server;
}

/// The bytes of the file section [id] of [document].
Future<List<int>> _bytesOf(WebworkDocument document, String id) async {
  final body = webworkFileBody(document.sections[id]!)!;
  return body.bytes ?? (await document.assets.assets[body.assetId]!.bytes());
}

/// Forge's office and PDF modules on their fakes, as Webforge's suite
/// registers its own; each records the file system its storage hook got.
class _Editors {
  final helpers = <ScriptedOfficeHelper>[];
  final deviceFiles = FakeOfficeDeviceFiles();
  final stored = <(TomFileSystem, Uri)>[];

  TomDocumentStorage? _storageOf(TomFileSystem fileSystem, Uri uri) {
    stored.add((fileSystem, uri));
    return tomDocumentStorageOf(fileSystem, uri);
  }

  late final office = forgeInScope(
    'tom_forge_office_lok',
    () => ForgeOfficeLokModule(
      files: TomFileSystemBinaryFiles(TomMemoryFileSystem()),
      storageOf: _storageOf,
      detect: (_) async => forgeOfficeFoundLibreOffice,
      libreOfficePath: () => null,
      setLibreOfficePath: (_) async {},
      launcherFor: (found) => FakeOfficeHelperLauncher(
        installation: found,
        channelFor: () {
          final helper = ScriptedOfficeHelper(
            'doc',
            fileSystem: TomMemoryFileSystem(),
            device: deviceFiles,
          );
          helpers.add(helper);
          return helper;
        },
      ),
      pickLibreOffice: () async => null,
      pickImage: () async => null,
      cleanUpHelpers: () async {},
      openExternal: (_) async {},
      windowFocus: const Stream.empty(),
      tileDecoder: forgeOfficeTestDecoder,
      installer: forgeOfficeTestInstaller(),
      deviceFiles: deviceFiles,
    ),
  );

  late final pdf = forgeInScope(
    'tom_forge_pdf_pdfium',
    () => ForgePdfiumModule(
      files: MemoryBinaryFiles(),
      storageOf: _storageOf,
      locatePdfium: () => forgePdfTestLibrary,
      startEngine: (_) async => FakePdfEngine(const {}),
      decoder: forgePdfTestDecoder,
      authorName: 'Tester',
      windowFocusRegained: const Stream.empty(),
    ),
  );
}

/// A Forge shell with a panel application, the Webwork module and Forge's
/// office and PDF modules, Webwork's application in front.
DefaultShellApi _host(
  WebworkForgeModule module,
  _Editors editors,
  GlobalKey<NavigatorState> navigatorKey,
) {
  final shell = DefaultShellApi.withDefaults(
    fileSystemSeed: const {},
    appName: 'webforge',
    navigatorKey: navigatorKey,
  );
  shell.applications.add(
    ForgeApplication(
      id: 'panels',
      title: 'Forge',
      layout: const PanelLayout(middlePanels: [MiddlePanelConfig()]),
    ),
  );
  (shell.modules as DefaultModuleRegistry).register(module);
  module.activate(shell);
  shell
    ..registerModule(editors.office)
    ..registerModule(editors.pdf);
  shell.applications.activate(webworkApplicationId);
  return shell;
}

typedef _Hosted = ({
  GlobalKey<NavigatorState> navigatorKey,
  DefaultShellApi shell,
  WebworkForgeModule module,
  ForgeWebworkEditor editor,
  FakeGitHubServer server,
  _Editors editors,
});

Future<_Hosted> _open(WidgetTester tester, Directory dir, String name) async {
  final server = (await tester.runAsync(_seeded))!;
  final device = Directory('${dir.path}/$name')..createSync();
  final module = WebworkForgeModule(
    dataDirectory: device.path,
    storageTiers: (storage) => webworkDesktopStorageTiers(
      tokens: storage.tokens,
      secrets: TomInMemorySecretStore(),
      dataDirectory: storage.dataDirectory,
      diagnostics: storage.diagnostics,
      gitHubClient: _client(server),
    ),
  );
  final editors = _Editors();
  final navigatorKey = GlobalKey<NavigatorState>();
  final shell = (await tester.runAsync(
    () async => _host(module, editors, navigatorKey),
  ))!;
  final editor = (await tester.runAsync(() => module.openDocument(_locator)))!;
  return (
    navigatorKey: navigatorKey,
    shell: shell,
    module: module,
    editor: editor,
    server: server,
    editors: editors,
  );
}

/// The Forge window of [h], as Webforge draws it.
Widget _window(_Hosted h) => MaterialApp(
  debugShowCheckedModeBanner: false,
  navigatorKey: h.navigatorKey,
  home: ForgeShellScaffold(
    shell: h.shell,
    layoutController: h.shell.layout as DefaultLayoutController,
    systemState: h.shell.systemState as DefaultSystemState,
    statusBarController: h.shell.statusBar,
    notificationManager: h.shell.notifications as DefaultNotificationManager,
  ),
);

/// Real time until [condition] holds, pumping between checks.
Future<void> _until(
  WidgetTester tester,
  bool Function() condition, {
  required String what,
}) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 300; i++) {
      await tester.pump();
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('$what did not happen within 6 s');
  });
}

/// Drops the tree and releases the modules inside the test body: their
/// timers are checked before any tear-down runs.
Future<void> _close(WidgetTester tester, _Hosted h) async {
  await tester.runAsync(() => tester.pumpWidget(const SizedBox()));
  h.editors.office.deactivate();
  h.editors.pdf.deactivate();
  h.module.deactivate();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  late Directory dir;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = tomWorkspaceZtmp().createTempSync('woneb15-');
  });

  tearDownAll(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  testWidgets('OFFICE-1: a .docx file section opens in Forge\'s '
      'LibreOfficeKit editor, inside the Webwork application [1228]', (
    tester,
  ) async {
    final h = await _open(tester, dir, 'device-1');
    final app = h.editor.app;
    final uri = app.sectionFiles.uriOfSection(_locator, _idLetter);
    expect(app.fileEditorsKit, same(h.shell));
    expect(
      forgeFileSystemFor(h.shell, uri),
      same(app.sectionFiles),
      reason: 'the module contributes the section files to Forge',
    );

    final choices = (await tester.runAsync(
      () => app.fileEditorsFor(const WebworkSectionTarget(_locator, _idLetter)),
    ))!;
    expect(choices.first.id, ForgeOfficeLokModule.lokChoiceId);
    expect(choices.first.isDefault, isTrue);

    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_window(h));
    await tester.pump();
    expect(h.shell.applications.active?.id, webworkApplicationId);
    choices.first.open();
    final office = h.shell.state.openEditors.singleWhere((e) => e.uri == uri);
    expect(office, isA<ForgeOfficeEditor>());
    expect(
      h.shell.applications.active?.id,
      webworkApplicationId,
      reason: 'the user stays in Webwork',
    );
    expect(app.tabs.kitEditors, [office]);
    expect(app.tabs.activeKitEditor, same(office));
    await _until(
      tester,
      () => find
          .descendant(
            of: find.byKey(const Key('webwork-application')),
            matching: find.byType(TomOfficeEditor),
          )
          .evaluate()
          .isNotEmpty,
      what: 'the office editor drawn inside the Webwork application',
    );

    // Closed from its pane (clean: unasked), Forge's editor closes too.
    expect(
      await tester.runAsync(() => app.tabs.layout.closeEditor(office)),
      isTrue,
    );
    await _until(
      tester,
      () => !h.shell.state.openEditors.contains(office),
      what: 'Forge closing the editor',
    );
    expect(app.tabs.kitEditors, isEmpty);
    final (fileSystem, _) = h.editors.stored.last;
    expect(fileSystem, same(app.sectionFiles));
    await _close(tester, h);
  });

  testWidgets('OFFICE-2: a save in Forge\'s editor writes the section, one '
      'undo step, and the document\'s Save commits it [1227]', (tester) async {
    final h = await _open(tester, dir, 'device-2');
    final app = h.editor.app;
    final document = app.workspace.documents[_locator]!;
    final uri = app.sectionFiles.uriOfSection(_locator, _idLetter);
    final choices = (await tester.runAsync(
      () => app.fileEditorsFor(const WebworkSectionTarget(_locator, _idLetter)),
    ))!;
    choices.first.open();
    final office = h.shell.state.openEditors.singleWhere(
      (e) => e.uri == uri,
    ) as ForgeOfficeEditor;
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: office.buildMain)),
      ),
    );
    final controller = office.controller;
    await _until(
      tester,
      () => controller.state == TomOfficeEditorState.open,
      what: 'the editor opening',
    );
    expect(controller.usesWorkingCopy, isTrue);

    h.editors.helpers.last.edit(' typed');
    await tester.pump();
    TomOfficeSaveOutcome? outcome;
    unawaited(controller.save().then((o) => outcome = o));
    await _until(tester, () => outcome != null, what: 'the save');
    expect(outcome, TomOfficeSaveOutcome.saved);
    await tester.pump();
    expect(
      utf8.decode(
        (await tester.runAsync(() => _bytesOf(document, _idLetter)))!,
      ),
      'doc typed',
    );
    expect(document.dirty, isTrue);
    expect(app.historyFor(_locator)?.canUndo, isTrue);

    // The document's Save, the way Forge does it: its save action on the
    // document's editor.
    await tester.binding.setSurfaceSize(null);
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: h.editor.buildMain)),
        ),
      ),
    );
    await tester.pump();
    final before = h.server.repo(_slug).refs['heads/main']!;
    await tester.runAsync(() async {
      expect(
        h.editor.executeAction(StandardEditingActions.saveActionId),
        isTrue,
      );
      for (var i = 0; i < 100 && document.dirty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    expect(document.dirty, isFalse);
    expect(h.server.repo(_slug).refs['heads/main'], isNot(before));
    final reread = (await tester.runAsync(
      () => _store(h.server).open(_locator),
    ))!;
    expect(
      utf8.decode(
        (await tester.runAsync(() => _bytesOf(reread.document, _idLetter)))!,
      ),
      'doc typed',
    );
    await _close(tester, h);
  });

  testWidgets('OFFICE-3: a .pdf file section opens in Forge\'s PDFium '
      'editor through the section files [1227]', (tester) async {
    final h = await _open(tester, dir, 'device-3');
    final app = h.editor.app;
    final uri = app.sectionFiles.uriOfSection(_locator, _idScan);
    final choices = (await tester.runAsync(
      () => app.fileEditorsFor(const WebworkSectionTarget(_locator, _idScan)),
    ))!;
    expect(choices.first.id, ForgePdfiumModule.pdfiumChoiceId);
    expect(choices.first.isDefault, isTrue);
    choices.first.open();
    final opened = h.shell.state.openEditors.where((e) => e.uri == uri);
    expect(opened.single, isA<ForgePdfEditor>());
    final (fileSystem, storedUri) = h.editors.stored.last;
    expect(fileSystem, same(app.sectionFiles));
    expect(storedUri, uri);
    await _close(tester, h);
  });

  testWidgets('OFFICE-4: Forge closing the editor takes it out of the '
      'Webwork pane [1228]', (tester) async {
    final h = await _open(tester, dir, 'device-4');
    final app = h.editor.app;
    final uri = app.sectionFiles.uriOfSection(_locator, _idScan);
    final choices = (await tester.runAsync(
      () => app.fileEditorsFor(const WebworkSectionTarget(_locator, _idScan)),
    ))!;
    choices.first.open();
    final pdf = h.shell.state.openEditors.singleWhere((e) => e.uri == uri);
    expect(app.tabs.kitEditors, [pdf]);
    expect(app.tabs.editorPanes.expand((p) => p), contains(pdf));
    await tester.runAsync(() => h.shell.editorHost.closeEditor(pdf));
    await tester.pump();
    expect(app.tabs.kitEditors, isEmpty);
    expect(app.tabs.editorPanes.expand((p) => p), isNot(contains(pdf)));
    await _close(tester, h);
  });
}
