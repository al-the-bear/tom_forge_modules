/// 07_woneb11 — office and PDF files in Webwork (D2 §2.5, D1 §7.13; WF-2):
/// the open documents' file sections as the kit's files.
///
/// - F1: a file section reads as a file; a write with the revision read
///   replaces its bytes as one undo step, a stale one is a conflict, a
///   read-only document refuses it;
/// - F2: the kit's file system joins the section files with the root's own,
///   each URI answered by the mount holding it;
/// - F3: the attachment view offers Open in the kit's default editor for the
///   file and Open with… for the others; they open the file section's URI;
/// - F4: graded none, Open and Open with… are not offered; a file no editor
///   takes keeps only Open externally and Save as;
/// - F5: Configuration's External tools shows each tool a kit module
///   contributes with what detection found, its install help while it is
///   not usable, and a path that is kept in the kit's state store and checked
///   again.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _doc = 'mem:/w/plan.webwork';
const _root = '10000000-0000-4000-9000-0000000b1100';
const _letter = '20000000-0000-4000-9000-0000000b1100';
const _blob = '30000000-0000-4000-9000-0000000b1100';

/// A module that contributes nothing but what a subclass adds.
abstract class _Module extends ForgeKitModule {
  @override
  String get displayName => runtimeType.toString();

  @override
  void activate(ForgeKitApi api) {}

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
}

/// Offers two editors for `.docx`: the default and another.
class _OfficeModule extends _Module {
  final opened = <(String, Uri)>[];

  ForgeKitEditorChoice _choice(String id) => ForgeKitEditorChoice(
    id: id,
    label: id == 'office.fake' ? 'Fake Writer' : 'Other Writer',
    icon: Icons.description,
    open: (uri) => opened.add((id, uri)),
  );

  @override
  List<ForgeKitEditorChoice> editorChoicesFor(Uri uri) => [
    if (uri.path.endsWith('.docx')) ...[
      _choice('office.fake'),
      _choice('office.other'),
    ],
  ];
}

/// A tool found only at the path `/apps/Tool.app`.
class _Tool extends ForgeExternalTool {
  final checked = <String?>[];

  @override
  String get id => 'tool';

  @override
  String get name => 'The Tool';

  @override
  Future<ForgeToolCopy> check(String? path) async {
    checked.add(path);
    return path == '/apps/Tool.app'
        ? ForgeToolCopy(path: path!, state: ForgeToolState.found, version: '2')
        : const ForgeToolCopy.missing();
  }

  @override
  Future<List<ForgeToolCopy>> autoDetect() async => const [];

  @override
  Widget? buildHelp(
    BuildContext context,
    ForgeToolCopy copy, {
    required Future<void> Function() checkAgain,
  }) => const Text('How to install The Tool', key: Key('tool-help'));
}

/// Contributes [_Tool] as an external tool.
class _ToolsModule extends _Module implements ForgeModuleExtrasProvider {
  final tool = _Tool();

  @override
  List<ForgeModuleExtra> get ownExtras => [
    ForgeExternalToolsExtra([tool]),
  ];
}

Future<(WebworkAppState, _OfficeModule)> _app(WidgetTester tester) async {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
  );
  addTearDown(app.dispose);
  final document = WebworkDocument(rootId: _root)
    ..attachSection(
      WebworkSection(
        id: _root,
        headline: 'Plan',
        type: WebworkBodyKind.container,
      ),
    );
  webworkAddFileSection(
    document,
    id: _letter,
    fileName: 'letter.docx',
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    parentId: _root,
  );
  webworkAddFileSection(
    document,
    id: _blob,
    fileName: 'data.bin',
    bytes: Uint8List.fromList([9, 9]),
    parentId: _root,
  );
  document.markClean();
  app.workspace.openDocument(
    WebworkOpenDocument(locator: _doc, document: document),
  );
  final module = _OfficeModule();
  app.kitApi = webworkKitApi(app)..registerModule(module);
  return (app, module);
}

Widget _attachment(WebworkAppState app, String sectionId) {
  final document = app.workspace.documents[_doc]!;
  return WebworkSectionEditorScope(
    host: app,
    child: Builder(
      builder: (context) => WebworkAttachmentView(
        data: WebworkContentViewContext(
          scope: app.renderScopeFor(document),
          section: document.sections[sectionId]!,
        ),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

Future<void> _pump(WidgetTester tester, WebworkAppState app, Widget w) async {
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(body: w),
      ),
    ),
  );
  await _settle(tester);
}

/// The error [body] ends in, run with real time; null when none.
Future<Object?> _errorOf(
  WidgetTester tester,
  Future<Object?> Function() body,
) => tester.runAsync<Object?>(() async {
  try {
    await body();
    return null;
  } on Object catch (error) {
    return error;
  }
});

void main() {
  testWidgets('F1: a file section reads and writes as a file [1227]', (
    tester,
  ) async {
    final (app, _) = await _app(tester);
    final files = app.sectionFiles;
    final uri = files.uriOfSection(_doc, _letter);
    expect(uri.pathSegments.last, 'letter.docx');
    final read = (await tester.runAsync(() => files.read(uri)))!;
    expect(read.bytes, [1, 2, 3, 4]);

    final stale = TomFileRevision.of(
      Uint8List.fromList([0]),
      DateTime.utc(2026),
    );
    expect(
      await _errorOf(
        tester,
        () => files.write(uri, Uint8List.fromList([5]), expected: stale),
      ),
      isA<TomFileConflict>(),
    );
    await tester.runAsync(
      () => files.write(
        uri,
        Uint8List.fromList([7, 7, 7]),
        expected: read.revision,
      ),
    );
    final document = app.workspace.documents[_doc]!;
    expect(webworkFileBody(document.sections[_letter]!)!.bytes, [7, 7, 7]);
    expect(app.workspace.isDirty(_doc), isTrue);
    expect(app.historyFor(_doc)?.canUndo, isTrue);

    app.setReadOnly(_doc, true);
    expect(
      await _errorOf(tester, () => files.write(uri, Uint8List.fromList([1]))),
      isA<TomFileSystemException>(),
    );
  });

  testWidgets('F2: the kit\'s file system answers each URI from its mount '
      '[1227]', (tester) async {
    final (app, _) = await _app(tester);
    final joined = app.kitApi.fileSystem as WebworkJoinedFileSystem;
    final section = app.sectionFiles.uriOfSection(_doc, _letter);
    expect(joined.mountOf(section), same(app.sectionFiles));
    expect(joined.pathOf(section), isNotNull);
    final memory = joined.mounts.last;
    final elsewhere = memory.uriOf('notes/a.txt');
    expect(joined.mountOf(elsewhere), same(memory));
    final nowhere = Uri.parse('webwork-file:/nowhere/x/y.docx');
    expect(
      joined.mountOf(nowhere),
      same(app.sectionFiles),
      reason: 'the scheme is the section files\' even for one not open',
    );
    expect(await tester.runAsync(() => joined.exists(nowhere)), isFalse);
  });

  testWidgets('F3: Open opens the default editor, Open with… the others, on '
      'the file section [1227]', (tester) async {
    final (app, module) = await _app(tester);
    await _pump(tester, app, _attachment(app, _letter));
    expect(
      find.text(
        'Opens in Fake Writer; a save writes the file back into this section.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('webwork-attachment-edit')));
    final uri = app.sectionFiles.uriOfSection(_doc, _letter);
    expect(module.opened, [('office.fake', uri)]);
    await tester.tap(
      find.byKey(const Key('webwork-attachment-open-with-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('webwork-attachment-editor-office.other')),
    );
    await tester.pumpAndSettle();
    expect(module.opened.last, ('office.other', uri));
  });

  testWidgets('F4: graded none, Open is not offered; a file no editor takes '
      'keeps Open externally and Save as only [1227]', (tester) async {
    final (app, _) = await _app(tester);
    await _pump(tester, app, _attachment(app, _blob));
    expect(find.byKey(const Key('webwork-attachment-edit')), findsNothing);
    expect(find.byKey(const Key('webwork-attachment-open')), findsOneWidget);
    await withAuthGrades(
      {
        'tom_webwork_ui.attachment.openInEditorButton': TomAuthState.none,
        'tom_webwork_ui.attachment.openWithButton': TomAuthState.none,
      },
      () async {
        await _pump(tester, app, _attachment(app, _letter));
        expect(find.text('Open'), findsNothing);
        expect(find.text('Open with…'), findsNothing);
      },
    );
  });

  testWidgets('F5: External tools shows the kit\'s tools, their help while '
      'unusable, and a path kept and checked again [1227]', (tester) async {
    final (app, _) = await _app(tester);
    await _pump(tester, app, const WebworkExternalToolsSettingsSection());
    expect(
      find.byKey(WebworkExternalToolsSettingsSection.emptyKey),
      findsOneWidget,
    );
    final tools = _ToolsModule();
    (app.kitApi as DefaultKitApi).registerModule(tools);
    await _pump(tester, app, const WebworkExternalToolsSettingsSection());
    expect(find.text('The Tool'), findsOneWidget);
    expect(find.text('Not found on this device.'), findsOneWidget);
    expect(find.byKey(const Key('tool-help')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('webwork-external-tool-path-tool')),
      '/apps/Tool.app',
    );
    await tester.tap(
      find.byKey(const ValueKey('webwork-external-tool-save-tool')),
    );
    await _settle(tester);
    expect(find.text('Found: version 2 at /apps/Tool.app'), findsOneWidget);
    expect(find.byKey(const Key('tool-help')), findsNothing);
    expect(
      await tester.runAsync(
        () => app.kitApi.stateStore.read(
          ForgeKitPreferences.externalToolPathKey('tool'),
        ),
      ),
      '/apps/Tool.app',
    );
    expect(tools.tool.checked.last, '/apps/Tool.app');
  });
}
