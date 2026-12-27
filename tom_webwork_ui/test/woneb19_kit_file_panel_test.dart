/// 07_woneb19 — a file of another file system in the kit's editors (WF-1,
/// WF-2):
///
/// - P1: a mounted file system answers its URIs before a mount rooted above
///   it, and no longer once unmounted; mounting twice mounts once, and the
///   joined system does not dispose what it did not make;
/// - P2: the kit file panel mounts its file system, shows Open for the
///   default editor and Open with… for the others, opening them on the URI;
/// - P3: a file no editor takes shows the fallback;
/// - P4: graded none, Open and Open with… are not offered.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// Offers two editors for `.docx`.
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

/// A memory file system that records whether it was disposed.
class _Tree extends TomMemoryFileSystem {
  _Tree() : super(root: Uri.directory('/work/'));

  bool disposed = false;

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}

(WebworkAppState, _OfficeModule) _app() {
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
  final module = _OfficeModule();
  app.kitApi = webworkKitApi(app)..registerModule(module);
  return (app, module);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
}

Future<void> _pump(
  WidgetTester tester,
  WebworkAppState app,
  TomFileSystem tree,
  String path,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body: WebworkKitFilePanel(
            uri: tree.uriOf(path),
            name: path,
            fileSystem: tree,
            fallback: const Text('no editor', key: Key('fallback')),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  test('P1: a mounted file system answers its URIs before one rooted above '
      'it [1227]', () async {
    final (app, _) = _app();
    addTearDown(app.dispose);
    final joined = app.kitApi.fileSystem as WebworkJoinedFileSystem;
    final tree = _Tree();
    await tree.write(tree.uriOf('a.docx'), Uint8List.fromList([1]));
    final uri = tree.uriOf('a.docx');
    final above = joined.mountOf(uri);
    expect(above, isNot(same(tree)), reason: 'the root\'s own mount at /');

    app.mountFiles(tree);
    app.mountFiles(tree);
    expect(joined.mounts.where((m) => identical(m, tree)), hasLength(1));
    expect(joined.mountOf(uri), same(tree));
    expect(joined.pathOf(uri), 'a.docx');
    expect((await joined.read(uri)).bytes, [1]);

    joined.unmount(tree);
    expect(joined.mountOf(uri), same(above));

    app.mountFiles(tree);
    await joined.dispose();
    expect(tree.disposed, isFalse);
    expect(joined.mounts, isNot(contains(tree)));
  });

  testWidgets('P2: Open and Open with… open the kit\'s editors on the file '
      '[1227]', (tester) async {
    final (app, module) = _app();
    addTearDown(app.dispose);
    final tree = _Tree();
    await tester.runAsync(
      () => tree.write(tree.uriOf('letter.docx'), Uint8List.fromList([1])),
    );
    await _pump(tester, app, tree, 'letter.docx');
    final joined = app.kitApi.fileSystem as WebworkJoinedFileSystem;
    expect(joined.mounts, contains(tree));
    expect(
      find.text(
        'Opens in Fake Writer on this file itself; a save writes it in place.',
      ),
      findsOneWidget,
    );
    final uri = tree.uriOf('letter.docx');
    await tester.tap(find.byKey(WebworkKitFilePanel.openKey));
    expect(module.opened, [('office.fake', uri)]);
    await tester.tap(find.byKey(WebworkKitFilePanel.openWithKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('webwork-open-with-office.other')));
    await tester.pumpAndSettle();
    expect(module.opened.last, ('office.other', uri));
  });

  testWidgets('P3: a file no editor takes shows the fallback [1227]', (
    tester,
  ) async {
    final (app, _) = _app();
    addTearDown(app.dispose);
    await _pump(tester, app, _Tree(), 'data.bin');
    expect(find.byKey(const Key('fallback')), findsOneWidget);
    expect(find.byKey(WebworkKitFilePanel.panelKey), findsNothing);
  });

  testWidgets('P4: graded none, Open and Open with… are not offered '
      '[1227]', (tester) async {
    final (app, module) = _app();
    addTearDown(app.dispose);
    await withAuthGrades(
      {
        'tom_webwork_ui.kitFile.openButton': TomAuthState.none,
        'tom_webwork_ui.kitFile.openWithButton': TomAuthState.none,
      },
      () async {
        await _pump(tester, app, _Tree(), 'letter.docx');
        expect(find.byKey(WebworkKitFilePanel.panelKey), findsOneWidget);
        expect(find.text('Open'), findsNothing);
        expect(find.text('Open with…'), findsNothing);
      },
    );
    expect(module.opened, isEmpty);
  });
}
