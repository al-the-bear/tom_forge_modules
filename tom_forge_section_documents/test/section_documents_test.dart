/// webwork 07_woneb25 — single-section Webwork documents in Forge, in a kit
/// test host.
///
/// - SD-1: a document of each form opens, its body and children read, and a
///   new body saved into the same container reads back; a document of more
///   than one section opens as none; a KDBX document without a key is
///   cancelled, with a wrong one refused.
/// - SD-2: the module claims only the three forms in a file system of the
///   application, opens each document in the kind of its body type through
///   the editor picker, shows an open editor again, and keeps a KDBX key for
///   the session.
/// - SD-3: the picker offers a content item only the kinds of its type, and
///   *Open With* every kind; a kind chosen for a document of another type
///   says so and opens nothing; a document of two sections is said so.
/// - SD-4: a document of two sections, of one section of a body type no
///   kind takes, or one this module cannot read, is handed on to a module registered after this one that
///   claims it too (Webforge's Webwork module), without the notice; a
///   single-section document of a kind's type stays this module's.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

final _now = DateTime.utc(2026, 12, 29, 10);
Credentials _key([String text = 'secret']) =>
    Credentials(ProtectedValue.fromString(text));

TomSingleSectionDocument _document(String bodyType, {String id = 'part-1'}) =>
    TomSingleSectionDocument.create(
      rootId: 'root-1',
      sectionId: id,
      title: 'Doc',
      bodyType: bodyType,
      body: {
        'cells': {
          'A1': {'value': 1},
        },
      },
      now: _now,
    );

Future<void> _store(TomFileSystem fs, Uri uri, TomDocumentParts parts) async {
  const bundle = TomBundleDocumentFormat();
  switch (TomDocumentForm.of(uri)!) {
    case TomDocumentForm.folder:
      await fs.create(uri, directory: true);
      await bundle.write(TomFileSystemBundleMedium(fs, uri), parts, now: _now);
    case TomDocumentForm.zip:
      await fs.write(uri, await bundle.writeZip(null, parts, now: _now));
    case TomDocumentForm.kdbx:
      await fs.write(
        uri,
        await const TomKdbxDocumentFormat().create(parts, _key()).save(),
      );
  }
}

/// The editor a test kind makes.
class _KindEditor extends ForgeEditor implements ForgeEditorOfType {
  _KindEditor(this.request, this.editorTypeId);

  final ForgeSectionEditorRequest request;

  @override
  final String editorTypeId;

  @override
  Uri get uri => request.document.uri;

  @override
  ValueListenable<bool> get isDirty => ValueNotifier(false);

  @override
  void markClean() {}

  @override
  String? getContent() => null;

  @override
  ValueListenable<String> get title => ValueNotifier('doc');

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => const IconData(0xe000);

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => const SizedBox();

  @override
  Widget buildCopy(BuildContext context) => const SizedBox();

  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.accept;
}

ForgeSectionKind _kind(String id, String bodyType) => ForgeSectionKind(
  id: id,
  bodyType: bodyType,
  label: ForgeText.literal(id),
  icon: const IconData(0xe001),
  create: (request) => _KindEditor(request, id),
);

/// A module registered after the documents module that claims every
/// `.webwork*` file too, as Webforge's Webwork module does.
class _Claimer extends ForgeKitModule {
  final List<Uri> opened = [];

  @override
  String get displayName => 'Claimer';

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

  @override
  bool openUri(Uri uri) {
    if (!uri.path.contains('.webwork')) return false;
    opened.add(uri);
    return true;
  }
}

/// An editor host that records the editors it is asked to show.
class _Host implements ForgeEditorHost {
  final List<ForgeEditor> shown = [];

  @override
  Future<void> showEditor(
    ForgeEditor editor, {
    bool focus = true,
    Object? placement,
  }) async => shown.add(editor);

  @override
  Future<bool> closeEditor(ForgeEditor editor) async => true;

  @override
  void bringToFront(ForgeEditor editor) {}

  @override
  Future<ForgeEditor?> openEditorFor(Uri uri, {Object? placement}) async =>
      null;
}

void main() {
  test('SD-1: a document of each form opens and saves [1229]', () async {
    final fs = TomMemoryFileSystem();
    for (final uri in [
      Uri.directory('/w/a.webwork'),
      Uri.file('/w/a.webwork.zip'),
      Uri.file('/w/a.webwork.kdbx'),
    ]) {
      await _store(fs, uri, _document(TomDocumentBodyTypes.spreadsheet).parts);
      final document = (await ForgeSectionDocument.open(
        fs,
        uri,
        keyFor: (_) async => _key(),
      ))!;
      expect(document.bodyType, TomDocumentBodyTypes.spreadsheet);
      expect(document.sectionId, 'part-1');
      expect(document.children, isEmpty);
      await document.save({
        'cells': {
          'A1': {'value': 2},
        },
      }, children: const []);
      final again = (await ForgeSectionDocument.open(
        fs,
        uri,
        keyFor: (_) async => _key(),
      ))!;
      expect(again.body, {
        'cells': {
          'A1': {'value': 2},
        },
      });
    }

    final kdbx = Uri.file('/w/a.webwork.kdbx');
    await expectLater(
      ForgeSectionDocument.open(fs, kdbx, keyFor: (_) async => null),
      throwsA(isA<ForgeSectionDocumentCancelled>()),
    );
    await expectLater(
      ForgeSectionDocument.open(fs, kdbx, keyFor: (_) async => _key('wrong')),
      throwsA(isA<KdbxInvalidKeyException>()),
    );

    final two = Uri.file('/w/two.webwork.zip');
    await _store(fs, two, _twoSections());
    expect(await ForgeSectionDocument.open(fs, two), isNull);
  });

  group('the module', () {
    late TomMemoryFileSystem fs;
    late _Host host;
    late DefaultKitApi api;
    late ForgeSectionDocumentsModule module;
    late int keysAsked;

    setUp(() {
      fs = TomMemoryFileSystem(root: Uri.directory('/w/'));
      host = _Host();
      keysAsked = 0;
      api = DefaultKitApi(
        editorHost: host,
        fileSystem: fs,
        stateStore: ForgeMemoryStateStore(),
      );
      // Constructed in its package's scope, where its texts are mounted.
      module = forgeInScope(
        'tom_forge_section_documents',
        () => ForgeSectionDocumentsModule(
          kinds: [
            _kind('sheetKind', TomDocumentBodyTypes.spreadsheet),
            _kind('boardKind', TomDocumentBodyTypes.kanban),
          ],
          keyFor: (_) async {
            keysAsked++;
            return _key();
          },
        ),
      );
      api.registerModule(module);
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    test(
      'SD-2: opens each document in the kind of its body type [1229]',
      () async {
        final sheet = Uri.file('/w/s.webwork.kdbx');
        final board = Uri.directory('/w/b.webwork');
        await _store(
          fs,
          sheet,
          _document(TomDocumentBodyTypes.spreadsheet).parts,
        );
        await _store(fs, board, _document(TomDocumentBodyTypes.kanban).parts);

        expect(module.openUri(Uri.file('/w/notes.csv')), isFalse);
        expect(module.openUri(Uri.file('/elsewhere/x.webwork.zip')), isFalse);

        expect(module.openUri(sheet), isTrue);
        await settle();
        expect(module.openUri(board), isTrue);
        await settle();
        expect(host.shown.map((e) => (e as ForgeEditorOfType).editorTypeId), [
          'sheetKind',
          'boardKind',
        ]);
        expect(module.editors, hasLength(2));

        // Open again: the editor already open is shown; the key was kept.
        api.state.addOpenEditor(host.shown.first);
        expect(module.openUri(sheet), isTrue);
        await settle();
        expect(identical(host.shown.last, host.shown.first), isTrue);
        expect(keysAsked, 1);
      },
    );

    test('SD-3: choices by type, Open With, another kind, two sections '
        '[1229]', () async {
      final sheet = Uri.file('/w/s.webwork.zip');
      await _store(
        fs,
        sheet,
        _document(TomDocumentBodyTypes.spreadsheet).parts,
      );
      final byType = await api.editorPicker.choicesFor(
        ForgeContentItem(sheet, contentType: TomDocumentBodyTypes.kanban),
      );
      expect(byType.choices.map((c) => c.id), ['boardKind']);
      expect(module.editorChoicesFor(sheet).map((c) => c.id), [
        'sheetKind',
        'boardKind',
      ]);
      expect(module.editorChoicesFor(Uri.file('/w/a.csv')), isEmpty);

      final notices = api.notifications as DefaultNotificationManager;
      module.editorChoicesFor(sheet).last.open(sheet);
      await settle();
      expect(host.shown, isEmpty);
      expect(notices.history.value.first.message, contains('s.webwork.zip'));
      expect(notices.history.value.first.message, contains('boardKind'));

      final two = Uri.file('/w/two.webwork.zip');
      await _store(fs, two, _twoSections());
      final before = notices.history.value.length;
      expect(module.openUri(two), isTrue);
      for (var i = 0; i < 100 && notices.history.value.length == before; i++) {
        await settle();
      }
      expect(host.shown, isEmpty);
      expect(
        notices.history.value.first.message,
        contains('holds more than one section'),
      );
    });

    test('SD-4: a document of two sections or of a type no kind takes goes '
        'to the next claimant, one of a kind\'s type stays [1230]', () async {
      final claimer = _Claimer();
      api.registerModule(claimer);
      final notices = api.notifications as DefaultNotificationManager;
      final two = Uri.file('/w/two.webwork.zip');
      final sheet = Uri.file('/w/s.webwork.zip');
      await _store(fs, two, _twoSections());
      await _store(
        fs,
        sheet,
        _document(TomDocumentBodyTypes.spreadsheet).parts,
      );

      expect(module.openUri(two), isTrue);
      for (var i = 0; i < 100 && claimer.opened.isEmpty; i++) {
        await settle();
      }
      expect(claimer.opened, [two]);
      expect(host.shown, isEmpty);
      expect(notices.history.value, isEmpty, reason: 'no notice');

      expect(module.openUri(sheet), isTrue);
      await settle();
      expect(claimer.opened, [two], reason: 'not handed on');
      expect(host.shown.map((e) => (e as ForgeEditorOfType).editorTypeId), [
        'sheetKind',
      ]);

      // One section of a body type no kind takes: handed on as well.
      final other = Uri.file('/w/other.webwork.zip');
      await _store(fs, other, _document('application/x-other').parts);
      expect(module.openUri(other), isTrue);
      for (var i = 0; i < 100 && claimer.opened.length < 2; i++) {
        await settle();
      }
      expect(claimer.opened, [two, other]);

      // One this module cannot read (another module's format or storage).
      final bad = Uri.file('/w/bad.webwork.zip');
      await fs.write(bad, Uint8List.fromList('not a zip'.codeUnits));
      expect(module.openUri(bad), isTrue);
      for (var i = 0; i < 100 && claimer.opened.length < 3; i++) {
        await settle();
      }
      expect(claimer.opened, [two, other, bad]);
      expect(notices.history.value, isEmpty, reason: 'no notice');
    });
  });
}

TomDocumentParts _twoSections() =>
    _document(TomDocumentBodyTypes.spreadsheet).parts.withRecords([
      {
        'id': 'root-1',
        'item_types': <Object?>[],
        'title': 'Doc',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'children': [
          {r'$ref': '#part-1'},
          {r'$ref': '#part-2'},
        ],
      },
      {
        'id': 'part-2',
        'item_types': <Object?>[],
        'title': 'More',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'body_type': TomDocumentBodyTypes.spreadsheet,
      },
    ]);
