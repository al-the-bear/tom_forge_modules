/// webwork 07_woneb18 — a file section through another app (OR-12: a phone
/// has no office editor): the attachment view of a host that offers
/// [WebworkAnotherAppActions].
///
/// - AA-1: *Open in another app* takes the place of *Open externally* and
///   hands the exact bytes over; a changed copy coming back is saved into
///   the section as one undo step, and said so;
/// - AA-2: *Take back a changed copy* saves the copy picked; a cancel or the
///   same bytes change nothing;
/// - AA-3: a read-only document is not written;
/// - AA-4: the buttons follow their grades;
/// - AA-5: a host without the round trip keeps *Open externally*;
/// - AA-6: *Add a file…* adds the picked file as a section of its type, as
///   a drop does (a phone takes no drop);
/// - AA-7: it is unavailable without a picker and on a read-only document.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomAuthState;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _idRoot = 'f1800000-0000-4000-8000-000000000001';
const _idDocx = 'f1800000-0000-4000-8000-000000000002';
const _locator = 'a.webwork';

final _original = Uint8List.fromList(utf8.encode('PK original docx'));
final _changed = Uint8List.fromList(utf8.encode('PK changed docx'));

/// A host that hands files to another app and takes copies back, in memory.
class _AnotherApp
    implements
        WebworkShellActions,
        WebworkAttachmentActions,
        WebworkAnotherAppActions,
        WebworkFilePickActions {
  final handed = <WebworkAttachmentFile>[];
  WebworkAttachmentFile? picked;
  final pickLabels = <String>[];

  @override
  Future<WebworkAttachmentFile?> pickFile({
    required String label,
    required List<String> extensions,
  }) async {
    pickLabels.add(label);
    return picked;
  }

  void Function(Uint8List bytes)? changed;
  Uint8List? pickAnswer;
  final opened = <WebworkAttachmentFile>[];

  @override
  Future<void> openInAnotherApp(
    WebworkAttachmentFile file, {
    required void Function(Uint8List bytes) changed,
  }) async {
    handed.add(file);
    this.changed = changed;
  }

  @override
  Future<Uint8List?> takeBackChangedCopy(WebworkAttachmentFile file) async =>
      pickAnswer;

  @override
  Future<void> openExternally(WebworkAttachmentFile file) async =>
      opened.add(file);

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Host actions without the round trip.
class _Plain implements WebworkShellActions, WebworkAttachmentActions {
  final opened = <WebworkAttachmentFile>[];

  @override
  Future<void> openExternally(WebworkAttachmentFile file) async =>
      opened.add(file);

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WebworkDocument _document() {
  final d = WebworkDocument(rootId: _idRoot)
    ..attachSection(
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    );
  webworkAddFileSection(
    d,
    id: _idDocx,
    fileName: 'letter.docx',
    bytes: _original,
    parentId: _idRoot,
  );
  d.markClean();
  return d;
}

WebworkAppState _state(WebworkDocument document, WebworkShellActions actions) {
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
  )..actions = actions;
  state.workspace.openDocument(
    WebworkOpenDocument(locator: _locator, document: document),
  );
  return state;
}

Widget _body(WebworkAppState state, WebworkDocument document) => MaterialApp(
  home: WebworkAppScope(
    state: state,
    child: Scaffold(
      body: WebworkSectionBody(
        data: WebworkContentViewContext(
          scope: state.renderScopeFor(document),
          section: document.sections[_idDocx]!,
        ),
      ),
    ),
  ),
);

Uint8List? _bytesOf(WebworkDocument document) =>
    webworkFileBody(document.sections[_idDocx]!)!.bytes;

Finder _button<T extends Widget>(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(T));

void main() {
  testWidgets('AA-1: Open in another app hands the bytes over; the changed '
      'copy is saved into the section as one undo step [1228]', (tester) async {
    final document = _document();
    final host = _AnotherApp();
    final state = _state(document, host);
    addTearDown(state.dispose);
    final history = WebworkUndoStack(document);
    addTearDown(history.dispose);
    await tester.pumpWidget(_body(state, document));
    await tester.pumpAndSettle();

    expect(find.text('Open in another app'), findsOneWidget);
    expect(find.text('Open externally'), findsNothing);
    expect(
      find.byKey(const Key('webwork-attachment-another-app')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('webwork-attachment-open')));
    await tester.pumpAndSettle();
    expect(host.handed.single.bytes, _original);
    expect(host.handed.single.name, 'letter.docx');
    expect(host.opened, isEmpty);

    host.changed!(_changed);
    await tester.pumpAndSettle();
    expect(_bytesOf(document), _changed);
    expect(history.undoCount, 1, reason: 'one undo step');
    expect(
      find.text('The changed letter.docx was saved into its section.'),
      findsOneWidget,
    );
    expect(find.textContaining('15 bytes'), findsOneWidget);

    await history.undo();
    expect(_bytesOf(document), _original);
  });

  testWidgets('AA-2: Take back a changed copy saves the copy picked; a '
      'cancel or the same bytes change nothing [1228]', (tester) async {
    final document = _document();
    final host = _AnotherApp();
    final state = _state(document, host);
    addTearDown(state.dispose);
    await tester.pumpWidget(_body(state, document));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('webwork-attachment-take-back')));
    await tester.pumpAndSettle();
    expect(_bytesOf(document), _original, reason: 'cancelled');
    expect(document.dirty, isFalse);

    host.pickAnswer = Uint8List.fromList(_original);
    await tester.tap(find.byKey(const Key('webwork-attachment-take-back')));
    await tester.pumpAndSettle();
    expect(document.dirty, isFalse, reason: 'the same bytes');
    expect(find.textContaining('was saved into'), findsNothing);

    host.pickAnswer = _changed;
    await tester.tap(find.byKey(const Key('webwork-attachment-take-back')));
    await tester.pumpAndSettle();
    expect(_bytesOf(document), _changed);
    expect(find.textContaining('was saved into its section'), findsOneWidget);
  });

  testWidgets('AA-3: a read-only document is not written [1228]', (
    tester,
  ) async {
    final document = _document();
    final host = _AnotherApp();
    final state = _state(document, host);
    addTearDown(state.dispose);
    state.setReadOnly(_locator, true);
    await tester.pumpWidget(_body(state, document));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('webwork-attachment-open')));
    await tester.pumpAndSettle();
    host.changed!(_changed);
    await tester.pumpAndSettle();
    expect(_bytesOf(document), _original);
    expect(
      find.text(
        'The changed letter.docx was not taken in: the document is '
        'read-only.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('AA-4: Take back graded none is left out, Open in another '
      'app graded disabled does nothing [1228]', (tester) async {
    final document = _document();
    final host = _AnotherApp();
    final state = _state(document, host);
    addTearDown(state.dispose);
    await withAuthGrades(
      {
        'tom_webwork_ui.attachment.takeBackButton': TomAuthState.none,
        'tom_webwork_ui.attachment.openInAnotherAppButton':
            TomAuthState.disabled,
      },
      () async {
        await tester.pumpWidget(_body(state, document));
        await tester.pumpAndSettle();
        expect(
          _button<OutlinedButton>('webwork-attachment-take-back'),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const Key('webwork-attachment-open')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(host.handed, isEmpty);
      },
    );
  });

  testWidgets('AA-5: a host without the round trip keeps Open externally '
      '[1228]', (tester) async {
    final document = _document();
    final host = _Plain();
    final state = _state(document, host);
    addTearDown(state.dispose);
    await tester.pumpWidget(_body(state, document));
    await tester.pumpAndSettle();
    expect(find.text('Open externally'), findsOneWidget);
    expect(find.byKey(const Key('webwork-attachment-take-back')), findsNothing);
    await tester.tap(find.byKey(const Key('webwork-attachment-open')));
    await tester.pumpAndSettle();
    expect(host.opened.single.bytes, _original);
  });

  WebworkAction addFile() =>
      webworkActions.firstWhere((a) => a.id == webworkAddFileId);

  testWidgets('AA-6: Add a file adds the picked file as a section of its '
      'type [1228]', (tester) async {
    final document = _document();
    final host = _AnotherApp()
      ..picked = WebworkAttachmentFile(
        name: 'report.pdf',
        mimeType: 'application/octet-stream',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 tiny')),
      );
    final state = _state(document, host);
    addTearDown(state.dispose);
    await tester.pumpWidget(_body(state, document));
    await tester.pumpAndSettle();
    final focus = WebworkActionFocus.at(
      state,
      const WebworkSectionTarget(_locator, _idRoot),
    );
    final action = addFile();
    expect(action.unavailable(state, focus), isNull);
    final before = document.sections.length;
    await action.run(
      tester.element(find.byKey(const Key('webwork-attachment'))),
      state,
      focus,
    );
    await tester.pumpAndSettle();
    expect(host.pickLabels.single, 'Add a file');
    expect(document.sections.length, before + 1);
    final added = document.sections.values.firstWhere(
      (s) => s.headline == 'report.pdf',
    );
    expect(webworkFileBody(added)!.mimeType, 'application/pdf');
    expect(document.slotOf(added.id)!.parentId, _idRoot);

    host.picked = null;
    await action.run(
      tester.element(find.byKey(const Key('webwork-attachment'))),
      state,
      focus,
    );
    expect(document.sections.length, before + 1, reason: 'cancelled');
  });

  testWidgets('AA-7: Add a file needs a picker and a writable document '
      '[1228]', (tester) async {
    final document = _document();
    final plain = _state(document, _Plain());
    addTearDown(plain.dispose);
    final target = const WebworkSectionTarget(_locator, _idRoot);
    expect(
      addFile().unavailable(plain, WebworkActionFocus.at(plain, target)),
      'This build cannot pick files.',
    );
    final picking = _state(_document(), _AnotherApp());
    addTearDown(picking.dispose);
    picking.setReadOnly(_locator, true);
    expect(
      addFile().unavailable(picking, WebworkActionFocus.at(picking, target)),
      'You may only read this document.',
    );
  });
}
