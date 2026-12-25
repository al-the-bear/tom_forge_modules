/// webwork 05a_woneb14 — the editor registry per MIME type, the attachment
/// view and a dropped file as an item (D2 §2.5).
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

const _idRoot = 'f1400000-0000-4000-8000-000000000001';
const _idText = 'f1400000-0000-4000-8000-000000000002';
const _idPdf = 'f1400000-0000-4000-8000-000000000003';
const _locator = 'a.webwork';

final _pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.7 tiny'));

/// Host actions that open and save in memory.
class _Actions implements WebworkShellActions, WebworkAttachmentActions {
  final opened = <WebworkAttachmentFile>[];
  final saved = <WebworkAttachmentFile>[];

  @override
  Future<void> openExternally(WebworkAttachmentFile file) async =>
      opened.add(file);

  @override
  Future<String?> saveAs(WebworkAttachmentFile file) async {
    saved.add(file);
    return '/saved/${file.name}';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _label(BuildContext context, WebworkContentViewContext data) =>
    Text('editor for ${data.section.headline}');

WebworkDocument _document() {
  final d = WebworkDocument(rootId: _idRoot)
    ..attachSection(
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    )
    ..attachSection(
      WebworkSection(
        id: _idText,
        headline: 'Notes',
        type: WebworkBodyKind.richtext,
      ),
    );
  d.insertChild(_idRoot, null, WebworkRef(sectionId: _idText));
  webworkAddFileSection(
    d,
    id: _idPdf,
    fileName: 'report.pdf',
    bytes: _pdfBytes,
    parentId: _idRoot,
  );
  d.markClean();
  return d;
}

WebworkAppState _state(
  WebworkDocument document, {
  WebworkShellActions? actions,
}) {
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

Widget _body(WebworkAppState state, WebworkDocument document, String id) =>
    MaterialApp(
      home: WebworkAppScope(
        state: state,
        child: Scaffold(
          body: WebworkSectionBody(
            data: WebworkContentViewContext(
              scope: state.renderScopeFor(document),
              section: document.sections[id]!,
            ),
          ),
        ),
      ),
    );

void main() {
  group('the registry is keyed by MIME type', () {
    test('WONEBF14-1: an exact type, then its family, then nothing; a '
        'container under null; short names made from the type', () {
      final registry = WebworkContentViewRegistry()
        ..register(WebworkBodyKind.richtext.bodyType, _label)
        ..register(WebworkBodyKind.container.bodyType, _label)
        ..register('text/*', _label, shortName: 'Text');
      expect(registry.hasBuilderFor(WebworkBodyTypes.richtext), isTrue);
      expect(registry.hasBuilderFor(null), isTrue, reason: 'a container');
      expect(registry.hasBuilderFor('text/plain'), isTrue);
      expect(registry.hasBuilderFor('application/pdf'), isFalse);
      expect(registry.shortNameOf('text/*'), 'Text');
      expect(registry.shortNameOf('application/pdf'), 'PDF');
      expect(registry.shortNameOf('text/markdown'), 'Markdown');
      expect(registry.shortNameOf(WebworkBodyTypes.list), 'List');
      expect(registry.shortNameOf(WebworkBodyTypes.spreadsheet), 'Spreadsheet');
      expect(webworkMimeFamilies('application/vnd.x+yaml'), [
        'application/*+yaml',
        'application/*',
      ]);
    });

    testWidgets('WONEBF14-2: a section opens in its type\'s editor; a foreign '
        'one with no editor in the attachment view; a Webwork type without '
        'one in the read-only fallback', (tester) async {
      final document = _document();
      final state = _state(document);
      addTearDown(state.dispose);
      state.registry.register(WebworkBodyKind.richtext.bodyType, _label);
      await tester.pumpWidget(_body(state, document, _idText));
      expect(find.text('editor for Notes'), findsOneWidget);

      await tester.pumpWidget(_body(state, document, _idPdf));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('webwork-attachment')), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.textContaining('PDF · 13 bytes'), findsOneWidget);

      state.registry.register('application/pdf', _label);
      await tester.pumpWidget(_body(state, document, _idText));
      await tester.pumpWidget(_body(state, document, _idPdf));
      expect(
        find.text('editor for report.pdf'),
        findsOneWidget,
        reason: 'an editor registered for a foreign type takes it',
      );
    });
  });

  group('the attachment view', () {
    testWidgets('WONEBF14-3: Open externally and Save as hand the exact bytes '
        'to the host', (tester) async {
      final document = _document();
      final actions = _Actions();
      final state = _state(document, actions: actions);
      addTearDown(state.dispose);
      await tester.pumpWidget(_body(state, document, _idPdf));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('webwork-attachment-open')));
      await tester.pumpAndSettle();
      expect(actions.opened.single.bytes, _pdfBytes);
      expect(actions.opened.single.mimeType, 'application/pdf');
      expect(actions.opened.single.name, 'report.pdf');

      await tester.tap(find.byKey(const Key('webwork-attachment-save')));
      await tester.pumpAndSettle();
      expect(actions.saved.single.bytes, _pdfBytes);
      expect(find.text('Saved as /saved/report.pdf'), findsOneWidget);
    });

    testWidgets('WONEBF14-4: without host actions the two are disabled and '
        'the view says why', (tester) async {
      final document = _document();
      final state = _state(document);
      addTearDown(state.dispose);
      await tester.pumpWidget(_body(state, document, _idPdf));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const Key('webwork-attachment-open')),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.text('This build can neither open nor save files.'),
        findsOneWidget,
      );
    });

    testWidgets('WONEBF14-5: the actions follow their grades: none hides '
        'Open externally, read leaves it shown and inert', (tester) async {
      final document = _document();
      final actions = _Actions();
      final state = _state(document, actions: actions);
      addTearDown(state.dispose);
      await withAuthGrades(
        {'tom_webwork_ui.attachment.openExternallyButton': TomAuthState.none},
        () async {
          await tester.pumpWidget(_body(state, document, _idPdf));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byKey(const Key('webwork-attachment-open')),
              matching: find.byType(FilledButton),
            ),
            findsNothing,
          );
        },
      );
      await withAuthGrades(
        {'tom_webwork_ui.attachment.*': TomAuthState.read},
        () async {
          await tester.pumpWidget(Container());
          await tester.pumpWidget(_body(state, document, _idPdf));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('webwork-attachment-save')),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          expect(actions.saved, isEmpty);
        },
      );
    });
  });

  group('a dropped file', () {
    testWidgets('WONEBF14-6: becomes a section of its MIME type after the '
        'section it was dropped on, one undo step for the whole drop', (
      tester,
    ) async {
      final document = _document();
      final state = _state(document);
      addTearDown(state.dispose);
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final history = WebworkUndoStack(document);
      addTearDown(history.dispose);
      final added = runWebworkAddFiles(
        context,
        document: document,
        section: document.sections[_idText]!,
        files: [
          WebworkDroppedFile(name: 'photo.png', bytes: Uint8List(3)),
          WebworkDroppedFile(
            name: 'notes.txt',
            bytes: Uint8List.fromList(utf8.encode('line\r\n')),
          ),
        ],
        host: state,
        author: 'ann',
      );
      await tester.pump();
      expect([for (final s in added) s.typeName], ['image/png', 'text/plain']);
      expect(
        [for (final c in document.sections[_idRoot]!.children) c.ref.sectionId],
        [_idText, added[0].id, added[1].id, _idPdf],
      );
      expect(webworkFileBody(added[0])!.bytes, Uint8List(3));
      expect(utf8.decode(webworkFileBody(added[1])!.bytes!), 'line\n');
      expect(find.text('Added 2 files, the first "photo.png"'), findsOneWidget);
      expect(history.undoCount, 1);
      await history.undo();
      expect(document.sections.containsKey(added[0].id), isFalse);
      expect(document.sections.containsKey(added[1].id), isFalse);
    });

    testWidgets('WONEBF14-8: a tab takes a drop through the host\'s drop '
        'source, and without one takes none', (tester) async {
      final document = _document();
      final state = _state(document);
      addTearDown(state.dispose);
      Widget region() => MaterialApp(
        home: WebworkAppScope(
          state: state,
          child: Scaffold(
            body: WebworkFileDropRegion(
              document: document,
              section: document.sections[_idText]!,
              child: const Text('tab body'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(region());
      expect(find.text('tab body'), findsOneWidget);
      expect(find.byKey(const Key('fake-drop')), findsNothing);

      // A source that drops one file when tapped, as a platform drop would.
      state.fileDrop = (context, {required onFiles, required child}) =>
          GestureDetector(
            key: const Key('fake-drop'),
            onTap: () => onFiles([
              WebworkDroppedFile(name: 'scan.pdf', bytes: _pdfBytes),
            ]),
            child: child,
          );
      await tester.pumpWidget(region());
      await tester.tap(find.byKey(const Key('fake-drop')));
      await tester.pump();
      final added = document.sections.values
          .where((s) => s.headline == 'scan.pdf')
          .single;
      expect(added.typeName, 'application/pdf');
      expect(find.text('Added "scan.pdf"'), findsOneWidget);
    });
  });
}
