/// 07_woneb15 — a file section through the save rules an office or PDF
/// editor writes by (`TomFileSystemBinaryFiles` over the section files):
///
/// - S1: a file section's path names it again, whatever its locator holds;
///   a URI names the section only with its own file name;
/// - S2: a save writes a temporary file beside the section (kept in memory,
///   listed in the section's folder) and replaces the section's file with
///   it — one undo step — the temporary file gone afterwards;
/// - S3: a replace against a revision that is no longer the section's is a
///   conflict, the section left as it was.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// A locator holding `/`, as every repository's and folder's does.
const _doc = 'mem:/office/notes/plan.webwork.zip';
const _root = '10000000-0000-4000-9000-0000000b1500';
const _letter = '20000000-0000-4000-9000-0000000b1500';

WebworkAppState _app() {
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
    bytes: Uint8List.fromList(utf8.encode('doc')),
    parentId: _root,
  );
  document.markClean();
  app.workspace.openDocument(
    WebworkOpenDocument(locator: _doc, document: document),
  );
  return app;
}

String _text(WebworkAppState app) => utf8.decode(
  webworkFileBody(app.workspace.documents[_doc]!.sections[_letter]!)!.bytes!,
);

void main() {
  test('S1: a file section\'s path names it again [1227]', () {
    final app = _app();
    addTearDown(app.dispose);
    final files = app.sectionFiles;
    final uri = files.uriOfSection(_doc, _letter);
    final path = files.pathOf(uri)!;
    expect(files.uriOf(path), uri);
    expect(files.sectionOf(files.uriOf(path))?.section.id, _letter);
    final beside = uri.resolve('.letter.docx.tom-save-1');
    expect(files.sectionOf(beside), isNull);
  });

  test('S2: a save replaces the section through a temporary file, one undo '
      'step [1227]', () async {
    final app = _app();
    addTearDown(app.dispose);
    final files = app.sectionFiles;
    final binary = TomFileSystemBinaryFiles(files);
    final path = files.pathOf(files.uriOfSection(_doc, _letter))!;
    expect(await binary.isWritable(path), isTrue);
    final read = await binary.revisionOf(path);

    final temporary = await binary.temporaryTarget(path);
    expect(temporary, endsWith('/.letter.docx.tom-save-1'));
    await files.write(
      files.uriOf(temporary),
      Uint8List.fromList(utf8.encode('doc typed')),
    );
    final folder = files.uriOf(path.substring(0, path.lastIndexOf('/')));
    expect(
      [for (final e in await files.list(folder)) e.name],
      ['letter.docx', '.letter.docx.tom-save-1'],
    );
    expect(_text(app), 'doc', reason: 'the temporary file is not the section');

    final result = await binary.replace(path, temporary, read);
    expect(result.outcome, TomBinaryReplaceOutcome.replaced);
    expect(_text(app), 'doc typed');
    expect(await files.exists(files.uriOf(temporary)), isFalse);
    expect(app.workspace.isDirty(_doc), isTrue);
    final history = app.historyFor(_doc)!;
    expect(history.canUndo, isTrue);
    await history.undo();
    expect(_text(app), 'doc');
  });

  test('S3: a replace against a stale revision is a conflict [1227]', () async {
    final app = _app();
    addTearDown(app.dispose);
    final files = app.sectionFiles;
    final binary = TomFileSystemBinaryFiles(files);
    final path = files.pathOf(files.uriOfSection(_doc, _letter))!;
    final read = await binary.revisionOf(path);
    await files.write(
      files.uriOfSection(_doc, _letter),
      Uint8List.fromList(utf8.encode('changed meanwhile')),
    );
    final result = await binary.save(path, utf8.encode('mine'), read);
    expect(result.outcome, TomBinaryReplaceOutcome.conflict);
    expect(_text(app), 'changed meanwhile');
  });
}
