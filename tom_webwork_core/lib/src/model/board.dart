/// The C4 kanban section body (D8 §5): its codec, the `match:` facets and the
/// sort keys.
///
/// The board itself — its columns, pins, projection and drop planning — is
/// `tom_board`'s; this file reads a `kanban` section's body into a
/// `tom_board` [Board] and writes it back in the §5.1 key order, byte for
/// byte as it was read, and states Webwork's facets of the `match:` grammar.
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
  static const headline = MatchSortKey('headline', caseInsensitive: true);
  static const due = MatchSortKey('due');
  static const priority = MatchSortKey('priority', descending: true);
  static const created = MatchSortKey('created', descending: true);
  static const updated = MatchSortKey('updated', descending: true);

  static const values = [headline, due, priority, created, updated];

  static MatchSortKey parse(String name) => MatchSortKey.parse(name, values);
}

// ── §5.2 `match:` conditions ──────────────────────────────────────────────

/// The facet names of the D8 §5.2 `match:` grammar, which are also the
/// property keys the lowered query reads. Public because the projection builds
/// lookups against them, and a lookup that guessed a key name would fail
/// silently (an unknown key reads as unset, which reads as "no match").
abstract final class WebworkMatchKey {
  static const type = 'type';
  static const category = 'category';
  static const status = 'status';
  static const priority = 'priority';
  static const due = 'due';

  /// D19 §3.3's item facet: the todo items whose `tags` include a listed
  /// value. It lowers onto the todo's own `tags` property
  /// ([webworkTodoTagsProperty]), so the evaluator, the todo index and the
  /// drop planner need no name of their own for it.
  static const tag = 'tag';
}

/// The D8 §5.2 `match:` grammar: Webwork's facets over `tom_query`'s
/// [MatchGrammar], which parses, validates, re-encodes and lowers them.
///
/// What is Webwork's is only this table: which facets there are, in the §5.1
/// order with D19's `tag` last; that a `type` names an item type and a
/// `status` / `priority` a todo's; that `category` matches below a path; that
/// `type`, `status`, `priority`, `due` and `tag` filter a section's items (what
/// makes a column an item-card column, §6.2); and that `due: overdue` holds
/// only on items not in the done group — the open statuses, a todo group
/// being no work.
final MatchGrammar webworkMatchGrammar = MatchGrammar([
  MatchValueFacet(
    WebworkMatchKey.type,
    item: true,
    check: (v) =>
        (TomItemType.tryWire(v) ??
                (throw FormatException('Unknown item type: "$v"')))
            .wire,
  ),
  const MatchValueFacet(WebworkMatchKey.category, hierarchical: true),
  MatchValueFacet(
    WebworkMatchKey.status,
    item: true,
    check: (v) => TomTodoStatus.fromWire(v).wire,
  ),
  MatchValueFacet(
    WebworkMatchKey.priority,
    item: true,
    check: (v) => TomTodoPriority.fromWire(v).wire,
  ),
  MatchDateFacet(
    WebworkMatchKey.due,
    item: true,
    overdueAlso: {
      WebworkMatchKey.status: [
        for (final s in TomTodoStatus.values)
          if (s != TomTodoStatus.completed &&
              s != TomTodoStatus.cancelled &&
              s != TomTodoStatus.group)
            s.wire,
      ],
    },
  ),
  const MatchValueFacet(
    WebworkMatchKey.tag,
    property: webworkTodoTagsProperty,
    item: true,
  ),
], label: 'board match');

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

/// A board column as its §5.1 mapping writes it: keys in the fixed order
/// `name, match, manual, milestone, sort, order`.
Map<String, Object?> _columnToMap(BoardColumn column) => {
  'name': column.name,
  if (column.match != null) 'match': column.match!.toMap(),
  if (column.manual) 'manual': true,
  if (column.milestone != null)
    'milestone': {'target': TomItem.encodeDate(column.milestone!.target)},
  if (column.sort != null) 'sort': column.sort!.name,
  if (column.manual)
    'order': [for (final a in column.order) webworkEncodeBoardAnchor(a)],
};

/// Whether the stored pin [anchor] names the light item [itemId] held by
/// [holderId]: written `#<item>` (format spec §7.4), or `#<holder>!<item>` as
/// format 1 wrote it.
bool webworkBoardPinNamesItem(
  BoardAnchor anchor, {
  required String holderId,
  required String itemId,
}) => anchor.itemId == null
    ? anchor.recordId == itemId
    : anchor.recordId == holderId && anchor.itemId == itemId;

/// A manual column's pin as format 2.0 writes it (format spec §7.4): `#<id>`
/// for a section and for an item alike, since an id is unique across a
/// document's sections and its light items (§3.7). Format 1's
/// `#<section>!<item>` is read as the item and written in the new form.
String webworkEncodeBoardAnchor(BoardAnchor anchor) =>
    '#${anchor.itemId ?? anchor.recordId}';

const _columnKeyOrder = ['name', 'match', 'manual', 'milestone', 'sort', 'order'];

/// Reads one §5.1 column: exactly one of `match` or `manual: true`; a manual
/// column takes no `sort` (its order is the order) and may carry a D19
/// milestone; a condition column takes no milestone.
BoardColumn _columnFromMap(Map<dynamic, dynamic> map) {
  for (final key in map.keys) {
    if (!_columnKeyOrder.contains(key)) {
      throw FormatException(
        'Unknown board column key: "$key". The keys are '
        '${_columnKeyOrder.join(", ")}.',
      );
    }
  }

  final name = map['name'];
  if (name is! String || name.isEmpty) {
    throw const FormatException('A board column requires a non-empty "name"');
  }

  final hasMatch = map.containsKey('match');
  final isManual = map['manual'] == true;
  if (hasMatch == isManual) {
    throw FormatException(
      'Board column "$name" must have exactly one of "match" or '
      '"manual: true".',
    );
  }

  if (isManual) {
    if (map.containsKey('sort')) {
      throw FormatException(
        'Board column "$name" is manual; "sort" is not meaningful on a '
        'manual column — its "order" list is the order.',
      );
    }
    final rawOrder = map['order'];
    if (rawOrder != null && rawOrder is! List) {
      throw FormatException('Board column "$name": "order" must be a list');
    }
    final rawMilestone = map['milestone'];
    if (rawMilestone != null && rawMilestone is! Map) {
      throw FormatException(
        'Board column "$name": "milestone" must be a mapping',
      );
    }
    return BoardColumn.manual(
      name: name,
      milestone: rawMilestone == null
          ? null
          : _milestoneFromMap(rawMilestone as Map, column: name),
      order: [
        for (final entry in (rawOrder as List? ?? const []))
          BoardAnchor.parse(entry.toString()),
      ],
    );
  }

  if (map.containsKey('milestone')) {
    throw FormatException(
      'Board column "$name" is a condition column; a milestone is a manual '
      'column, because its large todos are an explicit sequence, not a '
      'query (D19 §3.1).',
    );
  }
  final rawMatch = map['match'];
  if (rawMatch is! Map) {
    throw FormatException('Board column "$name": "match" must be a mapping');
  }
  return BoardColumn.condition(
    name: name,
    match: webworkMatchGrammar.parse(rawMatch),
    sort: map['sort'] == null
        ? null
        : WebworkBoardSortKeys.parse(map['sort'].toString()),
  );
}

/// D19 §3.1: `milestone: { target: yyyy-MM-dd }`, nothing else.
BoardMilestone _milestoneFromMap(
  Map<dynamic, dynamic> map, {
  required String column,
}) {
  for (final key in map.keys) {
    if (key != 'target') {
      throw FormatException(
        'Board column "$column": unknown milestone key "$key"',
      );
    }
  }
  final target = map['target'];
  if (target == null) {
    throw FormatException(
      'Board column "$column": a milestone requires a "target" date',
    );
  }
  return BoardMilestone(target: TomItem.decodeDate(target));
}

class WebworkBoardCodec {
  const WebworkBoardCodec();

  static const _keyOrder = ['sort', 'columns'];

  Board boardFromContent(Map<String, Object?> content) {
    for (final key in content.keys) {
      if (!_keyOrder.contains(key)) {
        throw FormatException(
          'Unknown kanban body key: "$key". Wave 1 accepts '
          '${_keyOrder.join(", ")}.',
        );
      }
    }
    final rawColumns = content['columns'];
    if (rawColumns != null && rawColumns is! List) {
      throw const FormatException('kanban "columns" must be a list');
    }
    return Board(
      sort: content['sort'] == null
          ? null
          : WebworkBoardSortKeys.parse(content['sort'].toString()),
      columns: [
        for (final column in (rawColumns as List? ?? const []))
          _columnFromMap(column as Map),
      ],
    )..checkAnchorsUnique();
  }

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
  Map<String, Object?> contentFromBoard(Board board) {
    board.checkAnchorsUnique();
    return {
      if (board.sort != null) 'sort': board.sort!.name,
      'columns': board.columns.map(_columnToMap).toList(),
    };
  }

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
