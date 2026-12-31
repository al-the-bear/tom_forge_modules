/// The board editor under Forge's undo conformance harness (the history
/// contract, `editor_component_contract.md` §2).
///
/// The document is a single-section kanban document whose first column's
/// name holds the harness's text after a fixed prefix (a column needs a
/// name, and one check starts from no text): typing is a rename of that
/// column (one step of the history, as every board edit is), and what a
/// view shows is the first column of the board its view draws. The editor
/// saves its container itself, so the document's state is its board, not
/// text.
/// Skipped, with the reasons: the caret check (a board has no text caret)
/// and replaced content (a single-section document is not text: the editor
/// answers false to `replaceContent`, and a container changed outside it
/// is opened again).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_board_ui/tom_board_ui.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_board_editor/tom_forge_board_editor.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';

final _now = DateTime.utc(2026, 12, 31, 10);

/// What every first column's name starts with; the text follows it.
const _prefix = 'Column ';

/// The texts the checks start from, each the first column's name of a
/// document opened before the checks run (opening a container is
/// asynchronous; the harness makes its subject synchronously).
const _savedTexts = ['saved', 'hello world', 'base', '', 'shared', 'old'];

final _documents = <String, ForgeSectionDocument>{};

Future<ForgeSectionDocument> _open(TomFileSystem fs, int i, String name) async {
  final uri = Uri.file('/w/undo$i.webwork.zip');
  final doc = TomSingleSectionDocument.create(
    rootId: 'root',
    sectionId: 'board',
    title: 'Work',
    bodyType: TomDocumentBodyTypes.kanban,
    body: {
      'columns': [
        {
          'name': '$_prefix$name',
          'match': {'status': 'not-started'},
        },
      ],
    },
    now: _now,
  );
  await fs.write(
    uri,
    await const TomBundleDocumentFormat().writeZip(null, doc.parts),
  );
  return (await ForgeSectionDocument.open(fs, uri))!;
}

/// Drives a [ForgeBoardEditor] through the checks over its first column's
/// name.
class _BoardSubject extends ForgeUndoSubject {
  _BoardSubject(String savedText)
    : editor = ForgeBoardEditor.document(
        ForgeSectionEditorRequest(
          document: _documents[savedText]!,
          module: ForgeTestModule(),
          save: (body, {children}) async => true,
        ),
        now: () => _now,
      );

  @override
  final ForgeBoardEditor editor;

  @override
  Future<void> type(WidgetTester tester, String text) async {
    editor.editBoard((board) => board.columns.first.name += text);
    await tester.pump();
  }

  @override
  String textOf(WidgetTester tester) =>
      editor.board.columns.first.name.substring(_prefix.length);

  @override
  String textOfView(WidgetTester tester, Finder view) => tester
      .widget<TomBoardView>(
        find.descendant(of: view, matching: find.byType(TomBoardView)),
      )
      .projection
      .columns
      .first
      .column
      .name
      .substring(_prefix.length);
}

void main() {
  setUpAll(() async {
    final fs = TomMemoryFileSystem();
    for (final (i, name) in _savedTexts.indexed) {
      _documents[name] = await _open(fs, i, name);
    }
  });

  runForgeUndoConformance(
    'Board editor',
    _BoardSubject.new,
    skip: const {
      ForgeUndoCheck.caretAfterUndoAndRedo:
          'a board has columns and cards, not a text caret',
      ForgeUndoCheck.replaceContentClearsHistory:
          'a single-section document is not text: replaceContent answers '
          'false, and a container changed outside the editor is opened again',
    },
  );
}
