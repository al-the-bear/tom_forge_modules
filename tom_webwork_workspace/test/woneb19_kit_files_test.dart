/// 07_woneb19 — office files and PDFs of a Workspace root in the kit's
/// editors (WF-1, WF-2):
///
/// - K1: a binary office file of a registered root shows Open and Open
///   with… instead of the refusal; Open opens the kit's default editor on
///   the root tree's URI, the root's tree mounted in the kit's file system,
///   so the storage hook gives the file's own local path;
/// - K2: Open with… opens another editor on the same URI;
/// - K3: a binary file no editor takes keeps the refusal.
@Timeout(Duration(seconds: 120))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_file_session/io.dart';
import 'package:tom_file_system/io.dart' show TomLocalFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_webwork_workspace/tom_webwork_workspace.dart';

late Directory _root;

/// A module offering two editors for `.docx` and `.pdf`.
class _OfficeModule extends ForgeKitModule {
  final opened = <(String, Uri)>[];

  @override
  String get displayName => 'office';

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

  ForgeKitEditorChoice _choice(String id) => ForgeKitEditorChoice(
    id: id,
    label: id == 'office.fake' ? 'Fake Office' : 'Other Viewer',
    icon: Icons.description,
    open: (uri) => opened.add((id, uri)),
  );

  @override
  List<ForgeKitEditorChoice> editorChoicesFor(Uri uri) => [
    if (uri.path.endsWith('.docx') || uri.path.endsWith('.pdf')) ...[
      _choice('office.fake'),
      _choice('office.other'),
    ],
  ];
}

Future<void> _real(WidgetTester tester, [Future<void> Function()? work]) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump();
    await tester.runAsync(() async {
      if (i == 0) await work?.call();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  }
  await tester.pump();
}

Future<(WebworkAppState, _OfficeModule)> _open(
  WidgetTester tester,
  String path,
) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
  final module = _OfficeModule();
  state.kitApi = webworkKitApi(state)..registerModule(module);
  final browser = WebworkWorkspaceBrowser();
  final host = registerWebworkWorkspace(state, browser: browser);
  addTearDown(() {
    host.dispose();
    browser.dispose();
    state.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: const Scaffold(body: WebworkShell()),
      ),
    ),
  );
  await _real(tester, () => browser.addRoot(_root.path));
  state.tabs.openFile(root: _root.path, path: path);
  await _real(tester);
  return (state, module);
}

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('woneb19_');
    File(p.join(_root.path, 'docs', 'letter.docx'))
      ..createSync(recursive: true)
      ..writeAsBytesSync([0x50, 0x4b, 3, 4, 0, 0, 0xff]);
    File(p.join(_root.path, 'scan.pdf')).writeAsBytesSync([
      0x25, 0x50, 0x44, 0x46, 0, 0xff, 0, //
    ]);
    File(p.join(_root.path, 'blob.bin')).writeAsBytesSync([0, 1, 2, 0, 255]);
  });
  tearDown(() => _root.deleteSync(recursive: true));

  testWidgets('K1: Open opens the default editor on the file\'s own path in '
      'the root [1227]', (tester) async {
    final (state, module) = await _open(tester, 'docs/letter.docx');
    expect(find.byKey(WebworkKitFilePanel.panelKey), findsOneWidget);
    expect(find.byKey(const Key('webwork-file-notice')), findsNothing);
    expect(
      find.text(
        'Opens in Fake Office on this file itself; a save writes it in '
        'place.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(WebworkKitFilePanel.openKey));
    await tester.pump();
    expect(module.opened, hasLength(1));
    final (editor, uri) = module.opened.single;
    expect(editor, 'office.fake');
    final joined = state.kitApi.fileSystem as WebworkJoinedFileSystem;
    final mount = joined.mountOf(uri);
    expect(mount, isA<TomLocalFileSystem>());
    expect(mount!.pathOf(uri), 'docs/letter.docx');
    final storage = tomDocumentStorageOf(mount, uri)!;
    expect(
      File(storage.localPath!).resolveSymbolicLinksSync(),
      File(p.join(_root.path, 'docs', 'letter.docx'))
          .resolveSymbolicLinksSync(),
    );
  });

  testWidgets('K2: Open with… opens another editor on the same file '
      '[1227]', (tester) async {
    final (_, module) = await _open(tester, 'scan.pdf');
    await tester.tap(find.byKey(WebworkKitFilePanel.openWithKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('webwork-open-with-office.other')));
    await tester.pumpAndSettle();
    expect(module.opened.single.$1, 'office.other');
    expect(module.opened.single.$2.path, endsWith('/scan.pdf'));
  });

  testWidgets('K3: a binary file no editor takes keeps the refusal [1227]', (
    tester,
  ) async {
    await _open(tester, 'blob.bin');
    expect(find.byKey(WebworkKitFilePanel.panelKey), findsNothing);
    expect(find.byKey(const Key('webwork-file-notice')), findsOneWidget);
  });
}
