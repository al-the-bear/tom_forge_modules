/// webwork 07_woneb25 — the board editor over a single-section board
/// document.
///
/// - BE-1: the board shows the section's items in their columns; a drop into
///   a condition column changes the item and un-pins it, one history step;
///   a column added is another; undo and redo walk them; Save writes the
///   body and the items into the container and marks the editor clean.
/// - BE-2: read-only, nothing changes and Undo, Redo and Save are refused.
/// - BE-3: undo and redo walk the history one edit at a time, and an edit
///   after an undo ends the redo future;
/// - BE-4: the history keeps the newest 100 edits (TomUndoStack's bound).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_board_ui/tom_board_ui.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_board_editor/tom_forge_board_editor.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

final _now = DateTime.utc(2026, 12, 29, 10);
final _uri = Uri.file('/w/work.webwork.zip');

Future<ForgeSectionDocument> _document(TomFileSystem fs) async {
  final doc = TomSingleSectionDocument.create(
    rootId: 'root',
    sectionId: 'board',
    title: 'Work',
    bodyType: TomDocumentBodyTypes.kanban,
    body: {
      'columns': [
        {
          'name': 'Open',
          'match': {'status': 'not-started'},
        },
        {
          'name': 'Done',
          'match': {'status': 'completed'},
        },
        {
          'name': 'Pinned',
          'manual': true,
          'order': ['#task-1'],
        },
      ],
    },
    children: [
      {
        'id': 'task-1',
        'title': 'Write',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
      },
      {r'$ref': '#elsewhere'},
    ],
    now: _now,
  );
  await fs.write(
    _uri,
    await const TomBundleDocumentFormat().writeZip(null, doc.parts),
  );
  return (await ForgeSectionDocument.open(fs, _uri))!;
}

ForgeBoardEditor _editor(ForgeSectionDocument document) =>
    ForgeBoardEditor.document(
      ForgeSectionEditorRequest(
        document: document,
        module: ForgeTestModule(),
        save: (body, {children}) async {
          await document.save(body, children: children, now: _now);
          return true;
        },
      ),
      now: () => _now,
    );

void main() {
  testWidgets('BE-1: drop, column, history, save [1229]', (tester) async {
    final fs = TomMemoryFileSystem();
    final document = (await tester.runAsync(() => _document(fs)))!;
    final editor = _editor(document);
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TomBoardView), findsOneWidget);
    expect(editor.getContent(), isNull);

    // The pinned card is in the manual column, not in Open.
    var projection = editor.projection;
    expect(projection.columns[0].cards, isEmpty);
    final card = projection.columns[2].cards.single;
    final plan = BoardDrop.plan(
      column: projection.board.columns[1],
      item: card.item!,
      record: card.record!,
      today: _now,
    );
    editor.applyDrop(card, plan);
    projection = editor.projection;
    expect(projection.columns[1].cards.single.itemId, 'task-1');
    expect(projection.columns[2].cards, isEmpty);
    expect(editor.items.single.status, TomTodoStatus.completed);
    expect(editor.isDirty.value, isTrue);

    editor.editBoard(
      (board) => board.columns.add(
        BoardColumn.condition(
          name: 'Urgent',
          match: boardMatchGrammar.parse({'priority': 'high'}),
        ),
      ),
    );
    expect(editor.board.columns.map((c) => c.name).last, 'Urgent');

    expect(editor.executeAction(StandardEditingActions.undoActionId), isTrue);
    expect(editor.board.columns, hasLength(3));
    expect(editor.executeAction(StandardEditingActions.undoActionId), isTrue);
    expect(editor.items.single.status, TomTodoStatus.notStarted);
    expect(editor.isDirty.value, isFalse);
    expect(editor.executeAction(StandardEditingActions.redoActionId), isTrue);
    expect(editor.items.single.status, TomTodoStatus.completed);

    expect(editor.executeAction(StandardEditingActions.saveActionId), isTrue);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(editor.isDirty.value, isFalse);
    final stored = (await tester.runAsync(
      () => ForgeSectionDocument.open(fs, _uri),
    ))!;
    expect((stored.children.first as Map)['status'], 'completed');
    // The reference slot is kept as it was.
    expect(stored.children.last, {r'$ref': '#elsewhere'});
    expect(
      (stored.body! as Map)['columns'],
      hasLength(3),
      reason: 'the pin left the manual column, the column is kept',
    );
  });

  test('BE-3: undo and redo restore each edit in turn; an edit after an '
      'undo leaves nothing to redo [0102]', () async {
    final editor = _editor(await _document(TomMemoryFileSystem()));
    String name() => editor.board.columns.first.name;
    void rename(String to) =>
        editor.editBoard((b) => b.columns.first.name = to);
    const undo = StandardEditingActions.undoActionId;
    const redo = StandardEditingActions.redoActionId;

    rename('A');
    rename('B');
    rename('C');
    for (final expected in ['B', 'A', 'Open']) {
      expect(editor.executeAction(undo), isTrue);
      expect(name(), expected);
    }
    expect(editor.isActionEnabled(undo), isFalse);
    expect(editor.isDirty.value, isFalse, reason: 'back to the document');
    for (final expected in ['A', 'B', 'C']) {
      expect(editor.executeAction(redo), isTrue);
      expect(name(), expected);
    }
    expect(editor.isActionEnabled(redo), isFalse);

    expect(editor.executeAction(undo), isTrue);
    expect(editor.isActionEnabled(redo), isTrue);
    rename('D');
    expect(editor.isActionEnabled(redo), isFalse, reason: 'future ended');
    expect(editor.executeAction(undo), isTrue);
    expect(name(), 'B');
  });

  test('BE-4: the history keeps the newest 100 edits [0102]', () async {
    final editor = _editor(await _document(TomMemoryFileSystem()));
    for (var i = 1; i <= 101; i++) {
      editor.editBoard((b) => b.columns.first.name = 'Column $i');
    }
    var undone = 0;
    while (editor.executeAction(StandardEditingActions.undoActionId)) {
      undone++;
    }
    expect(undone, 100);
    expect(editor.board.columns.first.name, 'Column 1');
  });

  testWidgets('BE-2: read-only changes nothing [1229]', (tester) async {
    final fs = TomMemoryFileSystem();
    final document = (await tester.runAsync(() => _document(fs)))!;
    final editor = _editor(document)..authorizationReadOnly.value = true;
    editor.editBoard((board) => board.columns.removeLast());
    final card = editor.projection.columns[2].cards.single;
    editor.applyDrop(
      card,
      BoardDrop.plan(
        column: editor.board.columns[1],
        item: card.item!,
        record: card.record!,
        today: _now,
      ),
    );
    expect(editor.board.columns, hasLength(3));
    expect(editor.items.single.status, TomTodoStatus.notStarted);
    expect(editor.isDirty.value, isFalse);
    for (final id in [
      StandardEditingActions.undoActionId,
      StandardEditingActions.redoActionId,
      StandardEditingActions.saveActionId,
    ]) {
      expect(editor.executeAction(id), isFalse, reason: id);
    }
    expect(editor.capabilities.isReadOnly, isTrue);
  });
}
