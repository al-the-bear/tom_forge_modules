/// The item record of format spec §3 as a mapping: an item's fields in their
/// groups, in §3.1 order — what a section's fragment holds around its body and
/// what a light item's inline entry holds whole (§3.7).
///
/// `TomItem`'s own map (`TomItem.toMap`) is the workspace todo files' flat
/// form, with their defaults: an absent `status` is `not-started` there and an
/// absent `item_types` is `[todo]`. A record is not a todo-file entry — an
/// item that is not a todo writes no `status` and no types, and reads back as
/// `none` with no types (§3.5.1, 02a_woneb1). This file maps the one onto the
/// other, so the record keeps every field the model has and the model stays
/// the one place the fields are parsed and checked.
library;

import 'package:tom_todo_model/tom_todo_model.dart';

import '../model/errors.dart';
import '../model/ref.dart';
import '../model/section.dart';

/// The record keys the groups gather (§3.5.1, §3.5.2): the planning group
/// without the derived `blocking`, which is never written.
const List<String> _dependencyKeys = [
  'dependencies',
  'blocked_by',
  'blocked_until',
  'comprised_of',
];

/// The flat todo-file key each base record key reads from — the two that
/// are named differently: a record's `headline` is a todo's `title`, and
/// `links.external` its `references`.
const String _flatTitle = 'title';
const String _flatReferences = 'references';
const String _flatRelated = 'related';

/// The timestamp form of §3.1 fields 15–16: UTC, `DateTime.toIso8601String`.
String webworkRecordTimestamp(DateTime value) =>
    value.toUtc().toIso8601String();

/// [item]'s record, keys in §3.1 order, every absent field and empty group
/// omitted. The body keys (19–22) and `children` (23) are a section's and are
/// passed in where the item has them: [body] holds `body_type`, `body`,
/// `presentation` and `template` as they are written, [children] the
/// `children` entries.
///
/// A computed item type is dropped (§3.1 field 2), `none` is not written
/// (§3.5.1), and `blocking` — derived — is never written (§3.1).
Map<String, Object?> webworkItemRecord(
  TomItem item, {
  Map<String, Object?> body = const {},
  List<Object?>? children,
}) {
  final flat = item.toMap();
  final types = [
    for (final type in item.itemTypes)
      if (TomItemType.tryWire(type)?.computed != true) type,
  ];
  final planning = <String, Object?>{
    for (final key in TomItem.planningFields)
      if (flat.containsKey(key) &&
          !(key == 'status' && flat[key] == TomTodoStatus.none.wire))
        key: flat[key],
  };
  final dependencies = <String, Object?>{
    for (final key in _dependencyKeys)
      if (flat.containsKey(key)) key: flat[key],
  };
  final links = <String, Object?>{
    if (flat[_flatReferences] case final Object external) 'external': external,
    if (flat[_flatRelated] case final Object related) 'related': related,
  };
  final workflow = item.workflow?.toMap() ?? const <String, Object?>{};
  final created = item.created;
  final updated = item.updated;
  return {
    'id': item.id,
    if (types.isNotEmpty) 'item_types': types,
    'headline': item.headline,
    if (item.summary != null) 'summary': item.summary,
    if (item.description != null) 'description': item.description,
    if (item.categories.isNotEmpty) 'categories': List.of(item.categories),
    if (item.tags.isNotEmpty) 'tags': List.of(item.tags),
    if (planning.isNotEmpty) 'planning': planning,
    if (dependencies.isNotEmpty) 'dependencies': dependencies,
    if (flat['assignees'] case final Object assignees) 'assignees': assignees,
    if (flat['memberships'] case final Object memberships)
      'memberships': memberships,
    if (links.isNotEmpty) 'links': links,
    if (item.source != null) 'source': item.source,
    if (item.notes != null) 'notes': item.notes,
    if (created != null) 'created': webworkRecordTimestamp(created),
    if (updated != null) 'updated': webworkRecordTimestamp(updated),
    if (item.author != null) 'author': item.author,
    if (item.editedBy != null) 'edited_by': item.editedBy,
    ...body,
    if (children != null && children.isNotEmpty) 'children': children,
    if (flat['people'] case final Object people) 'people': people,
    if (flat['mail'] case final Object mail) 'mail': mail,
    if (workflow.isNotEmpty) 'workflow': workflow,
    if (flat['issue'] case final Object issue) 'issue': issue,
  };
}

/// The record keys a section states itself rather than through its item
/// fields: its body and how it is shown, and its children.
const Set<String> webworkSectionRecordKeys = {
  'body_type',
  'body',
  'presentation',
  'template',
  'children',
};

/// The item [record] describes, without its children — the caller reads
/// those, since a section's and a light item's are held differently.
///
/// The record's own defaults: no `status` is `none`, no `item_types` is none
/// (§3.5.1, §3.1). A computed type is ignored (§3.1 field 2). A key the
/// record does not define, or a field of the wrong shape, is a
/// [WebworkFormatException].
TomItem webworkItemFromRecord(Map<String, Object?> record) {
  for (final key in record.keys) {
    if (!_recordKeys.contains(key)) {
      throw WebworkFormatException('unknown item key "$key"');
    }
  }
  final rawId = record['id'];
  if (rawId is! String || rawId.isEmpty) {
    throw const WebworkFormatException('record has no string "id" field');
  }
  final planning = _group(record, 'planning');
  final dependencies = _group(record, 'dependencies');
  final links = _group(record, 'links');
  final workflow = _group(record, 'workflow');
  for (final key in dependencies.keys) {
    if (!_dependencyKeys.contains(key)) {
      throw WebworkFormatException('unknown key "$key" in "dependencies"');
    }
  }
  for (final key in planning.keys) {
    if (!TomItem.planningFields.contains(key)) {
      throw WebworkFormatException('unknown key "$key" in "planning"');
    }
  }
  for (final key in links.keys) {
    if (key != 'external' && key != 'related') {
      throw WebworkFormatException('unknown key "$key" in "links"');
    }
  }
  final flat = <String, Object?>{
    'id': webworkCanonicalSectionId(rawId),
    'item_types': record['item_types'] ?? const <String>[],
    _flatTitle: record['headline'] ?? '',
    for (final key in const [
      'summary',
      'description',
      'categories',
      'tags',
      'assignees',
      'memberships',
      'source',
      'notes',
      'created',
      'updated',
      'author',
      'edited_by',
      'people',
      'mail',
      'issue',
    ])
      if (record.containsKey(key)) key: record[key],
    ...planning,
    'status': planning['status'] ?? TomTodoStatus.none.wire,
    ...dependencies,
    if (links.containsKey('external')) _flatReferences: links['external'],
    if (links.containsKey('related')) _flatRelated: links['related'],
    ...workflow,
  };
  try {
    return TomItem.fromMap(flat);
  } on FormatException catch (e) {
    throw WebworkFormatException(e.message);
  } on ArgumentError catch (e) {
    throw WebworkFormatException('${e.message}');
  }
}

/// The light item an inline `children` entry describes (§3.7), its own
/// children read the same way: nested light items and reference slots. A
/// light item holds no body: a `body_type`, `body` or `presentation` makes
/// the entry a format error naming it.
TomItem webworkLightItemFromRecord(Map<String, Object?> record) {
  for (final key in const ['body_type', 'body', 'presentation']) {
    if (record.containsKey(key)) {
      throw WebworkFormatException(
        'the inline item ${record['id']} holds "$key": an item with a body is '
        'a section with a part of its own',
      );
    }
  }
  final item = webworkItemFromRecord({
    for (final e in record.entries)
      if (e.key != 'children' && e.key != 'template') e.key: e.value,
  });
  if (record['template'] == true) item.template = true;
  final children = record['children'];
  if (children != null) {
    if (children is! List) {
      throw WebworkFormatException(
        '"children" of the inline item ${item.id} must be a list',
      );
    }
    item.container = TomItemContainer(
      children: [
        for (final entry in children) webworkItemChildFromEntry(entry, item.id),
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
  return TomItemInline(webworkLightItemFromRecord(map));
}

/// A light item's record, its own children included (§3.7).
Map<String, Object?> webworkLightItemRecord(TomItem item) => webworkItemRecord(
  item,
  body: {if (item.template) 'template': true},
  children: [
    for (final child in item.container?.children ?? const <TomItemChild>[])
      switch (child) {
        TomItemInline(:final item) => webworkLightItemRecord(item),
        _ => child.toMap(),
      },
  ],
);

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
      throw WebworkFormatException('a reference slot of $holderId has no "\$ref"');
    }
    return WebworkChild(
      ref: parseRef(ref),
      embedded: (map['embedded'] as bool?) ?? false,
      alias: map['alias'] as String?,
    );
  }
  return WebworkChild.inline(webworkLightItemFromRecord(map));
}

/// [child] as a section's `children` entry writes it.
Map<String, Object?> webworkSectionChildEntry(WebworkChild child) =>
    child.isInline
    ? webworkLightItemRecord(child.item!)
    : {
        r'$ref': child.ref.encode(),
        if (child.embedded) 'embedded': true,
        if (child.alias != null) 'alias': child.alias,
      };

Map<String, Object?> _group(Map<String, Object?> record, String key) {
  final value = record[key];
  if (value == null) return const {};
  if (value is! Map) {
    throw WebworkFormatException('"$key" must be a mapping');
  }
  return {for (final e in value.entries) e.key.toString(): e.value};
}

const Set<String> _recordKeys = {...TomItem.recordFields, 'issue'};
