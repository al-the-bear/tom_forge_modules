/// A smart list's items (format spec §7.11): what the item index holds that
/// its `match` condition and its filters select, in its sort order.
library;

import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../query/index_sections.dart';
import '../serialize/section_projection.dart';
import '../serialize/serialized_block.dart';
import 'board.dart';
import 'item_index.dart';
import 'section.dart';
import 'todo_list.dart';

/// The entries of [index] the smart list [section] selects (§7.11).
///
/// `match` is a D8 §5.2 condition, lowered for [today] (default the local
/// date) and evaluated by the index's one evaluator, so a smart list reads
/// `due: this-week` as a board column does. The `filters` narrow further:
/// `types` (the item types, computed in context), `lists` (the list or
/// journal an item is at home in or a member of, `#<id>`), `stores` (the
/// origins the index names its stores by: `section`, `collaboration`,
/// `todoFile`, `mail`), `categories` (at or below the path), `tags`,
/// `priorities` and `flagged`. `sort` is a D8 §5.3 key; without one the
/// index's order is kept.
///
/// A body that is not a smart list's — no `match`, a malformed condition — is
/// a [FormatException] naming the section, from the grammar.
List<TomIndexEntry<TomItem>> webworkSmartListItems(
  WebworkItemIndex index,
  WebworkSection section, {
  DateTime? today,
}) {
  final body = section.content;
  final rawMatch = body['match'];
  if (rawMatch is! Map) {
    throw FormatException(
      'Smart list "${section.headline}" has no "match" condition',
    );
  }
  final now = today ?? DateTime.now();
  final day = DateTime.utc(now.year, now.month, now.day);
  final condition = webworkMatchGrammar.parse(rawMatch).lower(today: day);
  final filters = body['filters'] is Map
      ? body['filters'] as Map
      : const <String, Object?>{};
  final selected = [
    for (final entry in index.query(condition))
      if (webworkSmartListFiltersAdmit(
        filters,
        entry,
        (key) => index.valueOf(entry, key),
      ))
        entry,
  ];
  return webworkSmartListSorted(selected, body['sort']);
}

/// The smart list's condition, lowered for [today]: the `match` of a
/// smart list's [body] (D1 §7.11). A body without one, or a malformed
/// condition, is a [FormatException].
TomPropertyQuery webworkSmartListCondition(
  Map<String, Object?> body, {
  required DateTime today,
}) {
  final rawMatch = body['match'];
  if (rawMatch is! Map) {
    throw const FormatException('A smart list needs a "match" condition');
  }
  final day = DateTime.utc(today.year, today.month, today.day);
  return webworkMatchGrammar.parse(rawMatch).lower(today: day);
}

/// [entries] in the order of the D8 §5.3 sort key [sort] (a smart list's
/// `sort`); as they are without one.
List<TomIndexEntry<TomItem>> webworkSmartListSorted(
  List<TomIndexEntry<TomItem>> entries,
  Object? sort,
) {
  if (sort is! String) return entries;
  return WebworkBoardSortKeys.parse(sort)
      .sorter<TomIndexEntry<TomItem>>(
        value: (entry) => _sortValue(entry.payload, sort),
        tieBreak: (entry) => [entry.ownerId, entry.id],
      )
      .sorted(entries);
}

/// Whether a smart list's [filters] (D1 §7.11) let [entry] through, its
/// computed properties (`type`, `category`) read with [valueOf] from the
/// index it is in — the one evaluation of the filters, for a smart list
/// section and for the areas' built-in lists alike.
bool webworkSmartListFiltersAdmit(
  Map<dynamic, dynamic> filters,
  TomIndexEntry<TomItem> entry,
  Object? Function(String key) valueOf,
) {
  final item = entry.payload;
  List<String> listOf(String key) => [
    for (final v in (filters[key] as List? ?? const [])) '$v',
  ];
  bool anyOf(String key, Iterable<String> values) {
    final wanted = listOf(key);
    return wanted.isEmpty || values.any(wanted.contains);
  }

  final types = (valueOf(WebworkMatchKey.type) as List?) ?? [];
  if (!anyOf('types', types.map((t) => '$t'))) return false;
  final lists = listOf(
    'lists',
  ).map((r) => r.startsWith('#') ? r.substring(1) : r);
  if (lists.isNotEmpty &&
      !lists.contains(entry.ownerId) &&
      !item.memberships.any(
        (m) =>
            lists.contains(m.ref.startsWith('#') ? m.ref.substring(1) : m.ref),
      )) {
    return false;
  }
  if (!anyOf('stores', [(entry.origin as WebworkIndexSource).name])) {
    return false;
  }
  final categories = listOf('categories');
  if (categories.isNotEmpty) {
    final has = (valueOf(WebworkMatchKey.category) as Iterable?) ?? [];
    final hit = has.any(
      (c) => categories.any((f) => c == f || '$c'.startsWith('$f/')),
    );
    if (!hit) return false;
  }
  if (!anyOf('tags', item.tags)) return false;
  if (!anyOf('priorities', [?item.priority?.wire])) return false;
  final flagged = filters['flagged'];
  if (flagged is bool && item.flag != flagged) return false;
  return true;
}

Object? _sortValue(TomItem item, String key) => switch (key) {
  'headline' => item.headline,
  'due' => item.due,
  'priority' => item.priority?.index,
  'created' => item.created,
  'updated' => item.updated,
  _ => null,
};

/// A smart list printed (D5 §7): its items as the todo list prints them, from
/// the item index over the document being printed — a print pass has no
/// folder store, so the collaboration todos are not among them.
List<WebworkSerializedBlock> webworkProjectSmartList(
  WebworkProjectionContext context,
) {
  const todos = WebworkTodoCodec();
  final index = WebworkItemIndex.build(
    sections: context.document.sections.values.toList(),
  );
  return [
    for (final entry in webworkSmartListItems(
      index,
      context.section,
      today: context.today,
    ))
      todos.projectItem(entry.payload),
  ];
}
