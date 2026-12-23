/// What a section is created with when its creator states no content.
///
/// Most types start empty, and an empty body is one the editor can start
/// from: a text body takes typing, a checklist offers *Add*, a sheet shows a
/// grid to type into without writing one (D7 §5.1). A board is the
/// exception: its columns are its body, and with none it shows nothing at
/// all — not even the todos the document already holds (D8 §6). So a new
/// board starts with the three status columns.
library;

import 'board.dart';
import 'section.dart';
import 'user_message.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_board/tom_board.dart';

/// The content [createSection] gives a section of [type] when none is stated,
/// or null for an empty body. [text] resolves the words it writes as data.
Map<String, Object?>? webworkNewSectionContent(
  WebworkBodyKind type, {
  String Function(ForgeText text) text = webworkUnresolvedText,
}) => switch (type) {
      WebworkBodyKind.kanban => const WebworkBoardCodec().contentFromBoard(
        webworkDefaultBoard(text: text),
      ),
      WebworkBodyKind.container ||
      WebworkBodyKind.richtext ||
      WebworkBodyKind.spreadsheet ||
      WebworkBodyKind.list ||
      WebworkBodyKind.calendar ||
      WebworkBodyKind.password ||
      WebworkBodyKind.dataset ||
      WebworkBodyKind.script ||
      WebworkBodyKind.md ||
      WebworkBodyKind.journal ||
      WebworkBodyKind.mindmap ||
      WebworkBodyKind.smartlist ||
      WebworkBodyKind.contacts ||
      WebworkBodyKind.foreign => null,
    };

/// A new board's columns (D8 §6): *To do*, *In progress* and *Done*, one
/// condition column per status a todo moves through, so every todo the board
/// reaches that is not blocked, cancelled or waiting on a decision shows at
/// once. They are ordinary columns, renamed and deleted like any other.
/// Their names are data in the creator's words, resolved by [text].
Board webworkDefaultBoard({
  String Function(ForgeText text) text = webworkUnresolvedText,
}) => Board(
  columns: [
    for (final (name, status) in [
      (
        const WebworkCoreText('board.toDoColumnText.label'),
        TomTodoStatus.notStarted,
      ),
      (
        const WebworkCoreText('board.inProgressColumnText.label'),
        TomTodoStatus.inProgress,
      ),
      (
        const WebworkCoreText('board.doneColumnText.label'),
        TomTodoStatus.completed,
      ),
    ])
      BoardColumn.condition(
        name: text(name),
        match: webworkMatchGrammar.parse({'status': status.wire}),
      ),
  ],
);
