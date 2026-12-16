/// An item in a fragment (format spec §3): the todo model's own flat form,
/// `TomItem.toMap` — what a workspace todo file holds — so a section's
/// fragment and a light item's inline entry are read and written by the
/// model, with no layout of Webwork's own between them. This file adds what
/// a fragment asks beyond a todo file: canonical ids, the keys a fragment
/// never holds, and the `children` entries (§3.2, §3.7).
library;

import 'package:tom_todo_model/tom_todo_model.dart';

import '../model/errors.dart';
import '../model/ref.dart';
import '../model/section.dart';

/// The keys a section states itself rather than through its item fields: its
/// body and how it is shown, and its children (§3.1 fields 19–23).
const Set<String> webworkSectionStatedKeys = {
  'body_type',
  'body',
  'presentation',
  'template',
  'children',
};

/// The todo-file keys a fragment never holds: `blocking` is derived from the
/// other items' `blocked_by` (§3.1), and `ref` makes an entry a reference to
/// a record elsewhere, which a section or a light item never is.
const Set<String> _neverWritten = {'blocking', 'ref'};

/// The keys of an item in a fragment, in the order they are written: the
/// todo model's flat form ([TomItem.fields]) without [_neverWritten].
final List<String> webworkItemFieldOrder = [
  for (final key in TomItem.fields)
    if (!_neverWritten.contains(key)) key,
];

/// [map] in [webworkItemFieldOrder], with the keys a fragment never holds
/// dropped.
Map<String, Object?> webworkOrderedItemMap(Map<String, Object?> map) => {
  for (final key in webworkItemFieldOrder)
    if (map.containsKey(key)) key: map[key],
};

/// The item [map] describes — the flat form a todo file holds — without its
/// children, which the caller reads (a section's and a light item's are held
/// differently).
///
/// The id comes back in canonical case (§2.3). An absent `item_types` is
/// `[todo]`, an absent `status` `not-started` on a todo and `none` on an item
/// that is none (the model's defaults). A key the flat form does not define,
/// a key a fragment never holds, or a field of the wrong shape is a
/// [WebworkFormatException].
TomItem webworkItemFromFlat(Map<String, Object?> map) {
  for (final key in map.keys) {
    if (!TomItem.fields.contains(key) || _neverWritten.contains(key)) {
      throw WebworkFormatException('unknown item key "$key"');
    }
  }
  final rawId = map['id'];
  if (rawId is! String || rawId.isEmpty) {
    throw const WebworkFormatException('item has no string "id" field');
  }
  try {
    return TomItem.fromMap({...map, 'id': webworkCanonicalSectionId(rawId)});
  } on FormatException catch (e) {
    throw WebworkFormatException(e.message);
  } on ArgumentError catch (e) {
    throw WebworkFormatException('${e.message}');
  } on TypeError catch (e) {
    throw WebworkFormatException('a field has the wrong shape ($e)');
  }
}

/// The light item an inline `children` entry describes (§3.7), its own
/// children read the same way: nested light items and reference slots. A
/// light item holds no body: a `body_type`, `body` or `presentation` makes
/// the entry a format error naming it.
TomItem webworkLightItemFromEntry(Map<String, Object?> entry) {
  for (final key in const ['body_type', 'body', 'presentation']) {
    if (entry.containsKey(key)) {
      throw WebworkFormatException(
        'the inline item ${entry['id']} holds "$key": an item with a body is '
        'a section with a part of its own',
      );
    }
  }
  final item = webworkItemFromFlat({
    for (final e in entry.entries)
      if (e.key != 'children') e.key: e.value,
  });
  final children = entry['children'];
  if (children != null) {
    if (children is! List) {
      throw WebworkFormatException(
        '"children" of the inline item ${item.id} must be a list',
      );
    }
    item.container = TomItemContainer(
      children: [
        for (final child in children) webworkItemChildFromEntry(child, item.id),
      ],
    );
  }
  return item;
}

/// One `children` entry of a light item, as the item model holds it.
TomItemChild webworkItemChildFromEntry(Object? entry, String holderId) {
  final map = _entry(entry, holderId);
  if (map.keys.first == r'$ref') {
    return TomItemSlot.fromMap(map);
  }
  return TomItemInline(webworkLightItemFromEntry(map));
}

/// A light item's inline entry, its own children included (§3.7): its flat
/// form without the keys a fragment never holds, at every depth.
Map<String, Object?> webworkLightItemEntry(TomItem item) {
  final map = webworkOrderedItemMap(item.toMap());
  final children = item.container?.children ?? const <TomItemChild>[];
  if (children.isNotEmpty) {
    map['children'] = [
      for (final child in children)
        switch (child) {
          TomItemInline(:final item) => webworkLightItemEntry(item),
          _ => child.toMap(),
        },
    ];
  }
  return map;
}

/// A `children` entry as a mapping, told apart by its first key (§3.2): a
/// mapping with `$ref` first is a slot, one with `id` first an inline item;
/// both, or neither, is a format error naming [holderId].
Map<String, Object?> _entry(Object? entry, String holderId) {
  if (entry is! Map || entry.isEmpty) {
    throw WebworkFormatException(
      'a "children" entry of $holderId is not a mapping',
    );
  }
  final map = {for (final e in entry.entries) e.key.toString(): e.value};
  final first = map.keys.first;
  final hasRef = map.containsKey(r'$ref');
  final hasId = map.containsKey('id');
  if (hasRef == hasId || (first != r'$ref' && first != 'id')) {
    throw WebworkFormatException(
      'a "children" entry of $holderId must start with "\$ref" (a reference '
      'slot) or "id" (an inline item), and not hold both',
    );
  }
  return map;
}

/// [WebworkChild]'s form of [entry] for a section's `children` (§3.2).
WebworkChild webworkSectionChildFromEntry(
  Object? entry,
  String holderId, {
  required WebworkRef Function(String ref) parseRef,
}) {
  final map = _entry(entry, holderId);
  if (map.keys.first == r'$ref') {
    for (final key in map.keys) {
      if (key != r'$ref' && key != 'embedded' && key != 'alias') {
        throw WebworkFormatException(
          'unknown key "$key" in a reference slot of $holderId',
        );
      }
    }
    final ref = map[r'$ref'];
    if (ref is! String) {
      throw WebworkFormatException(
        'a reference slot of $holderId has no "\$ref"',
      );
    }
    return WebworkChild(
      ref: parseRef(ref),
      embedded: (map['embedded'] as bool?) ?? false,
      alias: map['alias'] as String?,
    );
  }
  return WebworkChild.inline(webworkLightItemFromEntry(map));
}

/// [child] as a section's `children` entry writes it.
Map<String, Object?> webworkSectionChildEntry(WebworkChild child) =>
    child.isInline
    ? webworkLightItemEntry(child.item!)
    : {
        r'$ref': child.ref.encode(),
        if (child.embedded) 'embedded': true,
        if (child.alias != null) 'alias': child.alias,
      };
