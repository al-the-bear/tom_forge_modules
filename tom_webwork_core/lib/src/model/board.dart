/// The C4 kanban section body (D8 §5): its codec, the `match:` facets and the
/// sort keys.
///
/// The board itself — its columns, pins, projection and drop planning, the
/// body codec, the `match:` grammar and the sort keys — is `tom_board`'s;
/// this file binds a `kanban` section to it and keeps Webwork's names.
library;

import 'package:tom_board/tom_board.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'document.dart';
import 'mutation.dart';
import 'section.dart';
import 'item_index.dart';
import 'user_message.dart';

// ── §5.3 sort keys ────────────────────────────────────────────────────────

/// Board sort keys (D8 §5.3), as `tom_query` sort keys. Absent = source order.
///
/// Direction is a **property of the key**, not a user choice: the spec fixes
/// "critical > high > medium > low" and "newest first", so a `descending`
/// flag on the body would be a second way to say something the key already
/// says — and a way to say it wrongly.
abstract final class WebworkBoardSortKeys {
  static const headline = BoardSortKeys.headline;
  static const due = BoardSortKeys.due;
  static const priority = BoardSortKeys.priority;
  static const created = BoardSortKeys.created;
  static const updated = BoardSortKeys.updated;

  static const values = BoardSortKeys.values;

  static MatchSortKey parse(String name) => BoardSortKeys.parse(name);
}

// ── §5.2 `match:` conditions ──────────────────────────────────────────────

/// The facet names of the D8 §5.2 `match:` grammar, which are also the
/// property keys the lowered query reads. Public because the projection builds
/// lookups against them, and a lookup that guessed a key name would fail
/// silently (an unknown key reads as unset, which reads as "no match").
abstract final class WebworkMatchKey {
  static const type = BoardMatchKey.type;
  static const category = BoardMatchKey.category;
  static const status = BoardMatchKey.status;
  static const priority = BoardMatchKey.priority;
  static const due = BoardMatchKey.due;

  /// D19 §3.3's item facet: the todo items whose `tags` include a listed
  /// value. It lowers onto the todo's own `tags` property
  /// ([webworkTodoTagsProperty]).
  static const tag = BoardMatchKey.tag;
}

/// The D8 §5.2 `match:` grammar: `tom_board`'s [boardMatchGrammar], the one
/// statement of the board's facets every application reads a board with.
final MatchGrammar webworkMatchGrammar = boardMatchGrammar;

/// A `match:` condition built from typed values rather than read from YAML.
MatchCondition webworkMatchCondition({
  List<TomItemType> types = const [],
  List<String> categories = const [],
  List<TomTodoStatus> statuses = const [],
  List<TomTodoPriority> priorities = const [],
  MatchDateKeyword? dueKeyword,
  DateTime? dueFrom,
  DateTime? dueTo,
  List<String> tags = const [],
}) => webworkMatchGrammar.condition(
  values: {
    WebworkMatchKey.type: [for (final t in types) t.wire],
    WebworkMatchKey.category: categories,
    WebworkMatchKey.status: [for (final s in statuses) s.wire],
    WebworkMatchKey.priority: [for (final p in priorities) p.wire],
    WebworkMatchKey.tag: tags,
  },
  dates: {
    if (dueKeyword != null)
      WebworkMatchKey.due: MatchDateValue.keyword(dueKeyword)
    else if (dueFrom != null || dueTo != null)
      WebworkMatchKey.due: MatchDateValue.window(from: dueFrom, to: dueTo),
  },
);

/// The facets of a Webwork `match:` condition, typed.
extension WebworkMatchFacets on MatchCondition {
  List<TomItemType> get types => [
    for (final v in values(WebworkMatchKey.type)) TomItemType.tryWire(v)!,
  ];
  List<String> get categories => values(WebworkMatchKey.category);
  List<TomTodoStatus> get statuses => [
    for (final v in values(WebworkMatchKey.status)) TomTodoStatus.fromWire(v),
  ];
  List<TomTodoPriority> get priorities => [
    for (final v in values(WebworkMatchKey.priority))
      TomTodoPriority.fromWire(v),
  ];
  MatchDateKeyword? get dueKeyword => date(WebworkMatchKey.due)?.keyword;
  DateTime? get dueFrom => date(WebworkMatchKey.due)?.from;
  DateTime? get dueTo => date(WebworkMatchKey.due)?.to;
  List<String> get tags => values(WebworkMatchKey.tag);
}

// ── §5.1 columns ──────────────────────────────────────────────────────────

/// Whether the stored pin [anchor] names the light item [itemId] held by
/// [holderId]: written `#<item>` (format spec §7.4), or `#<holder>!<item>` as
/// format 1 wrote it.
bool webworkBoardPinNamesItem(
  BoardAnchor anchor, {
  required String holderId,
  required String itemId,
}) => boardAnchorNamesItem(anchor, holderId: holderId, itemId: itemId);

/// A manual column's pin as format 2.0 writes it (format spec §7.4): `#<id>`
/// for a section and for an item alike, since an id is unique across a
/// document's sections and its light items (§3.7). Format 1's
/// `#<section>!<item>` is read as the item and written in the new form.
String webworkEncodeBoardAnchor(BoardAnchor anchor) =>
    boardEncodeAnchor(anchor);

/// A `kanban` section's body as a `tom_board` [Board], through the body
/// codec of record ([BoardCodec]), and written back through the D2 §2.3
/// mutation API.
class WebworkBoardCodec {
  const WebworkBoardCodec();

  /// The body codec of record (`tom_board`), which a Forge board adapter
  /// reads and writes the same body with.
  static const _board = BoardCodec();

  Board boardFromContent(Map<String, Object?> content) =>
      _board.boardFromContent(content);

  Board boardFromSection(WebworkSection section) {
    if (section.type != WebworkBodyKind.kanban) {
      throw StateError(
        'Section ${section.id} is a ${section.type.name} section, not a kanban '
        'board.',
      );
    }
    return boardFromContent(section.content);
  }

  /// The body for [board]. Refuses a board that pins one anchor twice (§5.4),
  /// so the invariant holds on the write as well as on the read.
  Map<String, Object?> contentFromBoard(Board board) =>
      _board.contentFromBoard(board);

  /// Replaces [section]'s body with [board]'s, through the D2 §2.3 mutation
  /// API. Returns the inverse, or null when the body was already this.
  WebworkSectionEdit? storeBoardInSection(
    WebworkSection section,
    Board board, {
    ForgeText label = const WebworkCoreText('undo.editBoardText.label'),
  }) {
    if (section.type != WebworkBodyKind.kanban) {
      throw StateError(
        'Cannot store a board in ${section.id}: it is a ${section.type.name} '
        'section.',
      );
    }
    return webworkWriteContent(section, contentFromBoard(board), label: label);
  }
}
