/// The C4 kanban body model (D8 §5).
///
/// It lives in core rather than in the Flutter package for the reason D8 §3.3
/// already established for C3 (D-WONEPRP2-1): core owns the normative type as
/// a single source, core's own codecs read it, and the seam-S6 consumers named
/// by the spec are plain-Dart planners, not widgets. Only the *editor* needs
/// Flutter.
library;

import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'document.dart';
import 'mutation.dart';
import 'section.dart';
import 'todo_index.dart';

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
  static const modified = MatchSortKey('modified', descending: true);

  static const values = [headline, due, priority, created, modified];

  static MatchSortKey parse(String name) => MatchSortKey.parse(name, values);
}

// ── §5.4 anchor references ────────────────────────────────────────────────

/// A manual column's `order` entry: `#<section-uuid>[!<item-uuid>]` (§5.4).
///
/// Fragment-only by construction — a board projects over its own document's
/// resolved tree, where section UUIDs are unique, so a locator would name a
/// scope the board does not have.
class WebworkCardAnchor {
  final String sectionId;

  /// Pins an individual todo item; null pins the whole section.
  ///
  /// The `!` qualifier mirrors D7's `!A1` cell suffix and encodes the D2 §4.1
  /// `(sectionId, blockId?)` anchor in reference syntax.
  final String? itemId;

  const WebworkCardAnchor({required this.sectionId, this.itemId});

  bool get isItem => itemId != null;

  String encode() => '#$sectionId${itemId == null ? '' : '!$itemId'}';

  static WebworkCardAnchor parse(String reference) {
    if (!reference.startsWith('#')) {
      throw FormatException(
        'A board anchor must be fragment-only and start with "#": "$reference"',
      );
    }
    final body = reference.substring(1);
    if (body.isEmpty) {
      throw FormatException(
        'Board anchor has an empty section id: '
        '"$reference"',
      );
    }
    final bang = body.indexOf('!');
    if (bang < 0) return WebworkCardAnchor(sectionId: body);
    final sectionId = body.substring(0, bang);
    final itemId = body.substring(bang + 1);
    if (sectionId.isEmpty || itemId.isEmpty) {
      throw FormatException('Board anchor has an empty id part: "$reference"');
    }
    return WebworkCardAnchor(sectionId: sectionId, itemId: itemId);
  }

  @override
  bool operator ==(Object other) =>
      other is WebworkCardAnchor &&
      other.sectionId == sectionId &&
      other.itemId == itemId;

  @override
  int get hashCode => Object.hash(sectionId, itemId);

  @override
  String toString() => encode();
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
/// order with D19's `tag` last; that a `type` names a section type and a
/// `status` / `priority` a todo's; that `category` matches below a path; that
/// `status`, `priority`, `due` and `tag` filter a section's todo items (what
/// makes a column an item-card column, §6.2); and that `due: overdue` holds
/// only on items not in the done group — the open statuses, a todo group
/// being no work.
final MatchGrammar webworkMatchGrammar = MatchGrammar([
  MatchValueFacet(
    WebworkMatchKey.type,
    check: (v) => WebworkSectionType.parse(v).name,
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
  List<WebworkSectionType> types = const [],
  List<String> categories = const [],
  List<TomTodoStatus> statuses = const [],
  List<TomTodoPriority> priorities = const [],
  MatchDateKeyword? dueKeyword,
  DateTime? dueFrom,
  DateTime? dueTo,
  List<String> tags = const [],
}) => webworkMatchGrammar.condition(
  values: {
    WebworkMatchKey.type: [for (final t in types) t.name],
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
  List<WebworkSectionType> get types => [
    for (final v in values(WebworkMatchKey.type)) WebworkSectionType.parse(v),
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

// ── §5.1 columns and board ────────────────────────────────────────────────

/// One board column (D8 §5.1) — either a **condition** column or a **manual**
/// one, never both and never neither.
///
/// The invariant is carried by the two constructors rather than by a validate()
/// call: a column with both a `match` and an `order` is not a column in a bad
/// state, it is a thing the format has no meaning for.
class WebworkBoardColumn {
  /// Display-only and renameable — columns have **no stable id**, which is
  /// why kanban carries no block-level annotation anchors (§5.1).
  String name;

  /// Non-null exactly for condition columns.
  MatchCondition? match;

  /// Per-column sort override. Meaningful only on condition columns.
  MatchSortKey? sort;

  /// Anchor references, in display order. Populated only on manual columns.
  List<WebworkCardAnchor> order;

  /// D19 §3.1: the target date that makes a manual column a **milestone**.
  /// Null on every condition column and on a plain manual one.
  WebworkMilestone? milestone;

  WebworkBoardColumn.condition({
    required this.name,
    required MatchCondition this.match,
    this.sort,
  }) : order = [],
       milestone = null;

  WebworkBoardColumn.manual({
    required this.name,
    List<WebworkCardAnchor>? order,
    this.milestone,
  }) : match = null,
       sort = null,
       order = order ?? [];

  bool get manual => match == null;

  /// The canonical mapping, keys in §5.1 order as D19 §3.1 extends it
  /// (`name, match, manual, milestone, sort, order`).
  Map<String, Object?> toMap() => {
    'name': name,
    if (match != null) 'match': match!.toMap(),
    if (manual) 'manual': true,
    if (milestone != null) 'milestone': milestone!.toMap(),
    if (sort != null) 'sort': sort!.name,
    if (manual) 'order': order.map((a) => a.encode()).toList(),
  };

  static const _keyOrder = [
    'name',
    'match',
    'manual',
    'milestone',
    'sort',
    'order',
  ];

  static WebworkBoardColumn fromMap(Map<dynamic, dynamic> map) {
    for (final key in map.keys) {
      if (!_keyOrder.contains(key)) {
        throw FormatException(
          'Unknown board column key: "$key". The keys are '
          '${_keyOrder.join(", ")}.',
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
      return WebworkBoardColumn.manual(
        name: name,
        milestone: rawMilestone == null
            ? null
            : WebworkMilestone.fromMap(rawMilestone as Map, column: name),
        order: [
          for (final entry in (rawOrder as List? ?? const []))
            WebworkCardAnchor.parse(entry.toString()),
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
    return WebworkBoardColumn.condition(
      name: name,
      match: webworkMatchGrammar.parse(rawMatch),
      sort: map['sort'] == null
          ? null
          : WebworkBoardSortKeys.parse(map['sort'].toString()),
    );
  }
}

/// D19 §3.1's `milestone` block: a required, date-only target.
///
/// Only the shape lives here. What a milestone *means* — the computed and
/// actual dates, at-risk, progress — is D19's planning layer, read from this
/// block and never written into it.
class WebworkMilestone {
  /// The target day, at UTC midnight.
  final DateTime target;

  WebworkMilestone({required DateTime target})
    : target = DateTime.utc(target.year, target.month, target.day);

  Map<String, Object?> toMap() => {'target': TomItem.encodeDate(target)};

  static WebworkMilestone fromMap(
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
    return WebworkMilestone(target: TomItem.decodeDate(target));
  }

  @override
  bool operator ==(Object other) =>
      other is WebworkMilestone && other.target == target;

  @override
  int get hashCode => target.hashCode;
}

/// A kanban section body: an optional default sort plus the ordered columns.
class WebworkBoard {
  /// Board-default sort key; a column's own `sort` overrides it.
  MatchSortKey? sort;

  /// Column list order = display order, left to right.
  List<WebworkBoardColumn> columns;

  WebworkBoard({this.sort, List<WebworkBoardColumn>? columns})
    : columns = columns ?? [];

  /// The index of the manual column [anchor] is pinned in, or null.
  ///
  /// At most one: §5.4 makes "a reference appears in at most one manual column"
  /// a model invariant, which the codec enforces on read and write.
  int? manualColumnOf(WebworkCardAnchor anchor) {
    for (var i = 0; i < columns.length; i++) {
      if (columns[i].manual && columns[i].order.contains(anchor)) return i;
    }
    return null;
  }

  /// Pins [anchor] into the manual column at [column], at position [at] of its
  /// `order` (null appends) — **moving** it there from wherever it was pinned.
  ///
  /// A move, not an insert, because of the §5.4 invariant: an anchor already
  /// in another manual column leaves it, and one already in this column is
  /// re-positioned rather than duplicated. One body write, so the caller's
  /// single board store is one undo entry for both halves.
  void pin(WebworkCardAnchor anchor, {required int column, int? at}) {
    final target = columns[column];
    if (!target.manual) {
      throw ArgumentError.value(
        column,
        'column',
        'Column "${target.name}" is a condition column; only a manual column '
            'pins a card',
      );
    }
    var index = at ?? target.order.length;
    final existing = target.order.indexOf(anchor);
    if (existing >= 0 && existing < index) index -= 1;
    for (final c in columns) {
      if (c.manual) c.order.remove(anchor);
    }
    target.order.insert(index.clamp(0, target.order.length), anchor);
  }

  /// Throws when an anchor appears more than once across the manual columns
  /// (§5.4) — in two columns, or twice in one.
  void checkAnchorsUnique() {
    final seen = <WebworkCardAnchor, String>{};
    for (final column in columns) {
      if (!column.manual) continue;
      for (final anchor in column.order) {
        final first = seen[anchor];
        if (first != null) {
          throw FormatException(
            'Board anchor ${anchor.encode()} is pinned in '
            '${first == column.name ? 'column "$first" twice' : 'both "$first" and "${column.name}"'}; '
            'a reference may appear in at most one manual column (D8 §5.4).',
          );
        }
        seen[anchor] = column.name;
      }
    }
  }
}

/// Reads and writes the C4 body (D8 §5.1).
class WebworkBoardCodec {
  const WebworkBoardCodec();

  static const _keyOrder = ['sort', 'columns'];

  WebworkBoard boardFromContent(Map<String, Object?> content) {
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
    return WebworkBoard(
      sort: content['sort'] == null
          ? null
          : WebworkBoardSortKeys.parse(content['sort'].toString()),
      columns: [
        for (final column in (rawColumns as List? ?? const []))
          WebworkBoardColumn.fromMap(column as Map),
      ],
    )..checkAnchorsUnique();
  }

  WebworkBoard boardFromSection(WebworkSection section) {
    if (section.type != WebworkSectionType.kanban) {
      throw StateError(
        'Section ${section.id} is a ${section.type.name} section, not a kanban '
        'board.',
      );
    }
    return boardFromContent(section.content);
  }

  /// The body for [board]. Refuses a board that pins one anchor twice (§5.4),
  /// so the invariant holds on the write as well as on the read.
  Map<String, Object?> contentFromBoard(WebworkBoard board) {
    board.checkAnchorsUnique();
    return {
      if (board.sort != null) 'sort': board.sort!.name,
      'columns': board.columns.map((c) => c.toMap()).toList(),
    };
  }

  /// Replaces [section]'s body with [board]'s, through the D2 §2.3 mutation
  /// API. Returns the inverse, or null when the body was already this.
  WebworkSectionEdit? storeBoardInSection(
    WebworkSection section,
    WebworkBoard board, {
    String label = 'Edit board',
  }) {
    if (section.type != WebworkSectionType.kanban) {
      throw StateError(
        'Cannot store a board in ${section.id}: it is a ${section.type.name} '
        'section.',
      );
    }
    return webworkWriteContent(section, contentFromBoard(board), label: label);
  }
}
