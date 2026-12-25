/// webwork 05a_woneb17 — a large dropped file is an asset (format spec
/// §7.13): it opens in the attachment view from the asset store, and a file
/// over the document's per-object ceiling (D21 §4.3) is refused.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/tom_core_storage.dart' show TomStorage;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _idRoot = 'f1700000-0000-4000-8000-0000000000b1';
const _locator = 'a.webwork';
const _mib = 1024 * 1024;

/// A local backend that, like a remote one, takes objects of [limit] bytes
/// at most.
class _SmallStorage extends TomLocalFileSystemStorage {
  const _SmallStorage(this.limit);
  final int limit;
  @override
  int? get maxObjectBytes => limit;
}

/// Host actions that open in memory.
class _Actions implements WebworkShellActions, WebworkAttachmentActions {
  final opened = <WebworkAttachmentFile>[];

  @override
  Future<void> openExternally(WebworkAttachmentFile file) async =>
      opened.add(file);

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _bytes(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * 13 + 5) % 256]);

(WebworkAppState, WebworkDocument) _state({
  TomStorage backend = const TomLocalFileSystemStorage(),
  WebworkShellActions? actions,
}) {
  final document = WebworkDocument(rootId: _idRoot)
    ..attachSection(
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    )
    ..markClean();
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final state = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: [backend]),
    keys: keys,
  )..actions = actions;
  state.workspace.openDocument(
    WebworkOpenDocument(locator: _locator, document: document),
  );
  return (state, document);
}

Widget _app(WebworkAppState state, Widget child) => MaterialApp(
  home: WebworkAppScope(
    state: state,
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets('WONEBF17-U1: a dropped file above 1 MiB becomes an {asset} '
      'body, and the attachment view opens it with its exact bytes', (
    tester,
  ) async {
    final actions = _Actions();
    final (state, document) = _state(actions: actions);
    addTearDown(state.dispose);
    late BuildContext context;
    await tester.pumpWidget(
      _app(
        state,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final large = _bytes(_mib + 7);
    final added = runWebworkAddFiles(
      context,
      document: document,
      section: document.sections[_idRoot]!,
      files: [WebworkDroppedFile(name: 'scan.pdf', bytes: large)],
      host: state,
    );
    await tester.pump();
    final assetId = webworkFileAssetId(added.single)!;
    expect(document.assets.assets[assetId]!.kind, webworkFileAssetKind);

    await tester.pumpWidget(
      _app(
        state,
        WebworkSectionBody(
          data: WebworkContentViewContext(
            scope: state.renderScopeFor(document),
            section: added.single,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-attachment')), findsOneWidget);
    await tester.tap(find.byKey(const Key('webwork-attachment-open')));
    await tester.pumpAndSettle();
    expect(actions.opened.single.bytes, large);
    expect(actions.opened.single.mimeType, 'application/pdf');
  });

  testWidgets('WONEBF17-U2: a file the document\'s backend cannot take is '
      'left out and named; the rest of the drop is added', (tester) async {
    final (state, document) = _state(backend: const _SmallStorage(2 * _mib));
    addTearDown(state.dispose);
    expect(state.objectCeilingFor(document).effective, 2 * _mib);
    late BuildContext context;
    await tester.pumpWidget(
      _app(
        state,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final added = runWebworkAddFiles(
      context,
      document: document,
      section: document.sections[_idRoot]!,
      files: [
        WebworkDroppedFile(name: 'movie.mp4', bytes: _bytes(3 * _mib)),
        WebworkDroppedFile(name: 'note.txt', bytes: _bytes(10)),
      ],
      host: state,
    );
    await tester.pump();
    expect([for (final s in added) s.headline], ['note.txt']);
    expect(document.assets.assets, isEmpty);
    expect(
      find.text(
        'Not added: "movie.mp4" is larger than this document\'s '
        'storage takes',
      ),
      findsOneWidget,
    );
  });
}
