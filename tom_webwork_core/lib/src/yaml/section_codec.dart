import 'package:meta/meta.dart';
import 'package:tom_basics/utilities.dart';
import 'package:yaml/yaml.dart' as yaml;

import '../model/errors.dart';
import '../model/password_exclusion.dart';
import '../model/ref.dart';
import '../model/script.dart';
import '../model/section.dart';
import '../model/dataset.dart';

import 'item_fragment.dart';

/// Section ↔ YAML fragment codec (format spec §3, format 2.0).
///
/// A section's fragment is its item in the todo model's flat form
/// (`TomItem.toMap`, §3.1) — the form a workspace todo file holds — with its
/// `body_type` and body, how it is shown, and its `children` (reference slots
/// and the light items at home in it, inline, §3.7) in their places of that
/// form. The same fragment is the bundle section file and the KDBX entry's
/// `webwork.content` (§2.4).
class WebworkSectionCodec {
  const WebworkSectionCodec();

  /// Canonical map form of a section (what the YAML fragment contains), keys
  /// in [fieldOrder] (§3.4 rule 1): history diffing and merge equality compare
  /// fragments byte-wise, so a reordering is a spurious change.
  ///
  /// A **password section** is reduced to what §3.9 lets it carry — `id`,
  /// `item_types`, `title`, `categories`, the stamps and its `body_type` — and
  /// never its
  /// body: its secrets live in native KDBX fields (§7.6), and "never
  /// serialized to a fragment" has to hold on every path that can write one,
  /// a mode-b entry, a history snapshot and a merge comparison alike.
  ///
  /// A foreign section (D6 §1) is the mapping its stored fragment decodes to:
  /// this build cannot rebuild what it did not understand, so what it
  /// compares and hands on is what it read.
  Map<String, Object?> toMap(WebworkSection section) {
    if (section.isOpaque) return decodeMap(section.opaqueFragment ?? '');
    final flat = section.toMap();
    if (webworkWithholdsPasswordContent(section)) {
      return {
        for (final key in _passwordRecordKeys)
          if (flat.containsKey(key)) key: flat[key],
        'body_type': section.bodyType,
      };
    }
    final presentation = section.presentationView;
    final body = _canonicalBody(section);
    return webworkOrderedItemMap({
      for (final e in flat.entries)
        if (!webworkSectionStatedKeys.contains(e.key)) e.key: e.value,
      'body_type': ?section.bodyType,
      'body': ?body,
      if (presentation != null && !presentation.isEmpty)
        'presentation': presentation.toMap(),
      if (section.template) 'template': true,
      if (section.children.isNotEmpty)
        'children': [
          for (final child in section.children) webworkSectionChildEntry(child),
        ],
    });
  }

  /// The keys of a section, in the order they are written (seam S1: the
  /// declared field-order table a fragment is emitted by) — the todo model's
  /// flat form (`TomItem.fields`) without `blocking` and `ref`, which a
  /// fragment never holds.
  static final List<String> fieldOrder = List.unmodifiable(
    webworkItemFieldOrder,
  );

  /// The keys of a `children` reference slot, in order (§3.2) — the table
  /// the conformance suites hold [WebworkChild]'s emission to.
  @visibleForTesting
  static const List<String> childFieldOrder = [r'$ref', 'embedded', 'alias'];

  /// The designated block-scalar key of the `script` body (D33 §2.3).
  static const List<String> scriptSourcePath = ['body', 'source'];

  /// [section]'s body as the fragment writes it, or null when there is none:
  /// a vendor type's mapping in the order §3.4 rule 1 requires of it (§7), a
  /// text type's string, nothing for a plain container.
  ///
  /// Each body-bearing type has its §7 list here: known keys in the listed
  /// order, then anything the list does not name **sorted by code point**
  /// (§3.4's woneprp9 rule — a reader that does not know a key must still
  /// preserve it, and insertion order would make the bytes depend on the
  /// order a writer happened to learn it). The same rule orders the item
  /// mappings §7 lists beneath a body and sorts the open mappings (`cells`, a
  /// mindmap's `layout`, a column's `match`). `richtext.blocks` is the
  /// dialect's own list and is left opaque, as §7.1 says.
  ///
  /// Total by construction: a value that is not the shape its schema
  /// describes is passed through untouched, so a build re-saves a section it
  /// does not fully understand rather than corrupting one it could have
  /// preserved. An empty mapping is no body (§3.1 field 20).
  Object? _canonicalBody(WebworkSection section) {
    if (section.type.isText) {
      final text = section.content[WebworkTextBody.key];
      return text is String && text.isNotEmpty ? text : null;
    }
    final content = section.content;
    final Map<String, Object?>? body = switch (section.type) {
      WebworkBodyKind.dataset => _canonicalDatasetBody(content),
      WebworkBodyKind.richtext => tomOrderedMapping(content, const [
        'format',
        'blocks',
      ]),
      WebworkBodyKind.spreadsheet => _canonicalSpreadsheetBody(content),
      WebworkBodyKind.list => tomOrderedMapping(content, const ['sort']),
      WebworkBodyKind.kanban => tomOrderedMapping(
        content,
        const ['sort', 'columns'],
        nested: {'columns': _canonicalKanbanColumns},
      ),
      WebworkBodyKind.calendar => tomOrderedMapping(
        content,
        const ['appointments'],
        nested: {'appointments': (v) => _orderedItems(v, _appointmentKeys)},
      ),
      // D33 §2.4 normalization is a writer's duty, and every writer in this
      // codebase does it; running it here as well makes "no `\r` survives
      // into a fragment" hold for a caller that built a body by hand.
      WebworkBodyKind.script => tomOrderedMapping(
        webworkNormalizeScriptContent(content),
        const ['language', 'source'],
      ),
      WebworkBodyKind.journal => tomOrderedMapping(
        content,
        const ['sort', 'icon', 'members'],
        nested: {'members': (v) => _orderedItems(v, _membershipKeys)},
      ),
      WebworkBodyKind.mindmap => tomOrderedMapping(
        content,
        const ['central', 'layout', 'members'],
        nested: {
          'layout': (v) => _sortedMapping(
            v,
            nested: (node) => node is Map<Object?, Object?>
                ? tomOrderedMapping(node, const ['x', 'y', 'collapsed'])
                : node,
          ),
          'members': (v) => _orderedItems(v, _membershipKeys),
        },
      ),
      WebworkBodyKind.smartlist => tomOrderedMapping(
        content,
        const ['match', 'filters', 'sort'],
        nested: {
          'match': (v) => _sortedMapping(v),
          'filters': (v) => v is Map<Object?, Object?>
              ? tomOrderedMapping(v, _smartlistFilterKeys)
              : v,
        },
      ),
      WebworkBodyKind.contacts => tomOrderedMapping(
        content,
        const ['contacts'],
        nested: {'contacts': (v) => _orderedItems(v, _contactKeys)},
      ),
      WebworkBodyKind.container => null,
      // A password body is never written (§7.6); a foreign one is held in
      // its fragment, which [toMap] answers from before a body is read.
      WebworkBodyKind.password || WebworkBodyKind.foreign => null,
      WebworkBodyKind.md => null,
    };
    return body == null || body.isEmpty ? null : body;
  }

  /// Serializes a section to its canonical YAML fragment.
  ///
  /// The designated block-scalar keys of §3.4 rule 4 are written as literal
  /// block scalars ([emit]); every other string follows rule 4.
  ///
  /// A foreign section (D6 §1) encodes to the fragment it was read from, byte
  /// for byte — the format-compatibility half of extensibility: a section of
  /// a type this build does not know survives a load and a save unchanged.
  String encode(WebworkSection section) =>
      section.isOpaque ? section.opaqueFragment ?? '' : emit(toMap(section));

  /// [record] — a fragment's mapping, [toMap]'s form — as YAML, with the
  /// designated block-scalar keys of §3.4 rule 4 written as literal blocks:
  /// `description` and `notes` of the record and of every light item inline
  /// in it, when they hold a line break; a text body, when it holds one; and
  /// the `script` body's `source` whenever it is not empty.
  String emit(Map<String, Object?> record) {
    final script = record['body_type'] == WebworkBodyTypes.script;
    return tomEmitYamlDocument(
      record,
      blockScalar: (path, value) => _isBlockScalar(path, value, script: script),
    );
  }

  static bool _isBlockScalar(
    List<Object> path,
    String value, {
    required bool script,
  }) {
    if (script && _isScriptSource(path)) return true;
    final key = path.last;
    final recordPath = path.sublist(0, path.length - 1);
    if (!_isRecordPath(recordPath)) return false;
    if (key == 'description' || key == 'notes') return value.contains('\n');
    if (recordPath.isEmpty && key == 'body') return value.contains('\n');
    return false;
  }

  static bool _isScriptSource(List<Object> path) =>
      path.length == 2 && path[0] == 'body' && path[1] == 'source';

  /// Whether [path] leads to an item record: the top, or a light item inline
  /// in a record's `children`, at any depth.
  static bool _isRecordPath(List<Object> path) {
    if (path.length.isOdd) return false;
    for (var i = 0; i < path.length; i += 2) {
      if (path[i] != 'children' || path[i + 1] is! int) return false;
    }
    return true;
  }

  /// [encode], verified against the §3.4 round-trip requirement: the fragment
  /// is decoded and re-encoded, and a fragment whose bytes do not survive is
  /// refused with a [WebworkFormatException] naming the section and
  /// [location] — writers must not persist one.
  ///
  /// Used where a part is **written** (a bundle file, a `.history/` snapshot, a
  /// KDBX `webwork.content`), not on every comparison: a part left untouched
  /// because its stored bytes already equal the fragment passed when it was
  /// written. Values the emitter has no round-trippable spelling for — a NaN, a
  /// non-string key, a `DateTime` inside a body — are what this catches.
  String encodeChecked(WebworkSection section, {String? location}) {
    final fragment = encode(section);
    String? reread;
    Object? failure;
    try {
      reread = encode(decode(fragment));
    } on Object catch (e) {
      failure = e;
    }
    if (reread != fragment) {
      throw WebworkFormatException(
        'the fragment of section ${section.id} does not survive the §3.4 '
        'round trip${failure == null ? '' : ' ($failure)'}; refusing to write it',
        location: location,
      );
    }
    return fragment;
  }

  /// Parses a YAML fragment back into a section.
  ///
  /// Lenient, as D33 §2.3 rule 5 requires: any representation that decodes to
  /// the string is accepted — a quoted, folded or differently indented
  /// block-scalar value loads, and is rewritten canonically by the next
  /// [encode]. A fragment the parser rejects because a tab sits in a block
  /// scalar's indentation throws [WebworkBlockScalarTabException] naming the
  /// line (§2.5), so the store can report the cause against the part; any
  /// other parse failure is a [WebworkFormatException] (D2 §8.3).
  WebworkSection decode(String yamlText) =>
      fromMap(decodeMap(yamlText), fragment: yamlText);

  /// The YAML fragment [yamlText] as a plain mapping, before it becomes a
  /// section. Same error contract as [decode].
  Map<String, Object?> decodeMap(String yamlText) {
    final Object? parsed;
    try {
      parsed = yaml.loadYaml(yamlText);
    } on yaml.YamlException catch (e) {
      final line = webworkBlockScalarTabLine(yamlText);
      if (line != null) {
        throw WebworkBlockScalarTabException(line, parserMessage: e.message);
      }
      throw WebworkFormatException(
        'fragment is not well-formed YAML: '
        '${e.message}',
      );
    }
    final plain = tomYamlToPlain(parsed);
    if (plain is! Map<String, Object?>) {
      throw const WebworkFormatException('fragment is not a YAML mapping');
    }
    return plain;
  }

  /// Builds a section from its decoded fragment.
  ///
  /// UUID-shaped ids come back in canonical lower case (§2.3), the id and
  /// every `$ref` alike. A fragment that lacks a required field (`id`,
  /// `created`, `updated`), holds a key §3.1 does not define or a field of
  /// the wrong shape, carries a `$ref` that breaks the §4.1 grammar, or gives
  /// a light item a body is rejected with a [WebworkFormatException] naming
  /// the section (D2 §8.3). The container is not known here; the store that
  /// read the fragment adds it ([WebworkFormatException.at]).
  ///
  /// A `body_type` this build has no kind for is **not** rejected: the
  /// section loads opaque (D6 §1, D1 §2.2) — [WebworkBodyKind.foreign],
  /// holding the type and [fragment], the text it was decoded from, which
  /// [encode] writes back verbatim. A caller with no text passes none, and the
  /// fragment is the mapping re-emitted. A foreign section is read leniently —
  /// only `id` is required — because its other fields are a later format's or
  /// another program's, and a reader that cannot judge them must not refuse
  /// them.
  WebworkSection fromMap(Map<String, Object?> map, {String? fragment}) {
    final rawId = map['id'];
    if (rawId is! String || rawId.isEmpty) {
      throw const WebworkFormatException('fragment has no string "id" field');
    }
    final id = webworkCanonicalSectionId(rawId);
    final bodyType = map['body_type'];
    if (bodyType != null && bodyType is! String) {
      throw WebworkFormatException(
        '"body_type" must be a MIME type string',
        sectionId: id,
      );
    }
    if (bodyType is String &&
        WebworkBodyKind.ofBodyType(bodyType) == WebworkBodyKind.foreign) {
      return _opaqueFromMap(map, id, bodyType, fragment ?? emit(map));
    }
    try {
      return _fromMap(map, id);
    } on WebworkFormatException catch (e) {
      throw e.at(sectionId: id);
    } on FormatException catch (e) {
      throw WebworkFormatException(e.message, sectionId: id);
    } on TypeError catch (e) {
      throw WebworkFormatException(
        'a field has the wrong shape ($e)',
        sectionId: id,
      );
    }
  }

  /// The foreign section (D6 §1) [map] describes. The title, categories
  /// and stamps are read where they have the §3.1 shape, for the tree and the
  /// placeholder to show, and default where they do not; `children` are not
  /// read, because the section's structure is as opaque as its body —
  /// nothing this build holds can rewrite a slot it would then have to write
  /// back.
  WebworkSection _opaqueFromMap(
    Map<String, Object?> map,
    String id,
    String bodyType,
    String fragment,
  ) {
    DateTime stamp(String key) {
      final raw = map[key];
      return (raw is String ? DateTime.tryParse(raw) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    final categories = map['categories'];
    final headline = map['title'];
    return WebworkSection(
      id: id,
      type: WebworkBodyKind.foreign,
      headline: headline is String ? headline : '',
      categories: [
        if (categories is List)
          for (final category in categories)
            if (category is String) category,
      ],
      created: stamp('created'),
      updated: stamp('updated'),
      content: WebworkOpaqueBody.of(bodyType, fragment),
    );
  }

  WebworkSection _fromMap(Map<String, Object?> map, String id) {
    final bodyType = map['body_type'] as String?;
    final children = map['children'];
    final type = WebworkBodyKind.ofBodyType(bodyType);
    if (type == WebworkBodyKind.container && map.containsKey('body')) {
      throw const WebworkFormatException('a "body" needs a "body_type"');
    }
    if (children != null && children is! List) {
      throw const WebworkFormatException('"children" must be a list');
    }
    if (type == WebworkBodyKind.journal && children != null) {
      throw const WebworkFormatException(
        'a journal holds no "children": its entries are memberships (§7.9)',
      );
    }
    // §3.9: a reader ignores on a password section what a writer drops.
    final password = webworkTypeWithholdsContent(type);
    _requiredString(map, 'created');
    _requiredString(map, 'updated');
    final record = webworkItemFromFlat({
      for (final e in map.entries)
        if (!webworkSectionStatedKeys.contains(e.key) &&
            (!password || _passwordRecordKeys.contains(e.key)))
          e.key: e.value,
    });
    return WebworkSection(
      id: id,
      type: type,
      headline: record.headline,
      categories: record.categories,
      created: record.created!,
      updated: record.updated!,
      content: password ? const {} : _contentFromBody(type, map['body']),
      children: password || children == null
          ? const []
          : [
              for (final entry in children as List)
                webworkSectionChildFromEntry(
                  entry,
                  id,
                  parseRef: (ref) => _parseRef(ref, id),
                ),
            ],
      presentation: password || map['presentation'] == null
          ? null
          : WebworkPresentation.fromMap(
              (map['presentation'] as Map).cast<String, Object?>(),
            ),
      template: !password && ((map['template'] as bool?) ?? false),
      source: password ? null : _source(map['source']),
      record: password ? null : record,
    );
  }

  /// The section's in-memory body ([WebworkSection.content]) for [raw], the
  /// fragment's `body`: a vendor type's mapping, a text type's string under
  /// [WebworkTextBody.key].
  static Map<String, Object?> _contentFromBody(
    WebworkBodyKind type,
    Object? raw,
  ) {
    if (raw == null) return const {};
    if (type.isText) {
      if (raw is! String) {
        throw const WebworkFormatException('a text "body" must be a string');
      }
      return WebworkTextBody.of(raw);
    }
    if (raw is! Map) {
      throw const WebworkFormatException('"body" must be a mapping');
    }
    return raw.cast<String, Object?>();
  }

  /// §3.1 field 13, checked against its one rule and nothing else: a scheme,
  /// a colon, at least one character. The scheme is not interpreted — the
  /// namespace is open (arc S18).
  static String? _source(Object? raw) {
    if (raw == null) return null;
    if (raw is! String || !webworkIsSectionSource(raw)) {
      throw WebworkFormatException(
        '"source" must be an external anchor of the form "<scheme>:<rest>", '
        'found ${raw is String ? '"$raw"' : raw.runtimeType}',
      );
    }
    return raw;
  }
}

/// The item keys a password section's fragment carries (§3.9).
const Set<String> _passwordRecordKeys = {
  'id',
  'item_types',
  'title',
  'categories',
  'created',
  'updated',
};

/// The string under [key], or the §8.3 rejection naming the field.
String _requiredString(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is String) return value;
  throw WebworkFormatException('fragment has no string "$key" field');
}

/// [ref] parsed, or the §4.1 rejection of the fragment holding it.
WebworkRef _parseRef(String ref, String sectionId) {
  try {
    return WebworkRef.parse(ref);
  } on FormatException catch (e) {
    throw WebworkFormatException(e.message, sectionId: sectionId);
  }
}

/// The 1-based line of the first tab that sits in a block scalar's
/// **indentation** in [text], or null when there is none (D33 §2.5).
///
/// A tab *after* a block's indentation is content and legal (D33 §2.4); one
/// before the indentation is reached is what makes the fragment ill-formed.
/// The block's indentation is the explicit indicator when the header has one,
/// else the first non-empty line's — as YAML infers it.
int? webworkBlockScalarTabLine(String text) {
  final header = RegExp(
    r'^( *)(?:- +)*[^#\s].*?:[ \t]+[|>]([1-9]?)[+-]?([1-9]?)[ \t]*(?:#.*)?$',
  );
  final lines = text.split('\n');
  int? parent; // the header line's indentation, while inside a block
  int? content; // the block's content indentation, once known
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].endsWith('\r')
        ? lines[i].substring(0, lines[i].length - 1)
        : lines[i];
    if (parent != null) {
      var spaces = 0;
      while (spaces < line.length && line.codeUnitAt(spaces) == 0x20) {
        spaces++;
      }
      final rest = line.substring(spaces);
      final blank = rest.trim().isEmpty;
      final tabAt = rest.startsWith('\t');
      if (tabAt && (content == null || spaces < content)) {
        if (content != null || spaces > parent || !blank) return i + 1;
      }
      if (blank) continue;
      if (content == null && spaces > parent) {
        content = spaces;
        continue;
      }
      if (content != null && spaces >= content) continue;
      parent = null;
      content = null;
    }
    final match = header.firstMatch(line);
    if (match != null) {
      parent = match.group(1)!.length;
      final digit = match.group(2)!.isNotEmpty
          ? match.group(2)!
          : match.group(3)!;
      content = digit.isEmpty ? null : parent + int.parse(digit);
    }
  }
  return null;
}

/// A membership's keys (§3.8), as a journal's or a mindmap's `members`
/// list them.
const _membershipKeys = [r'$ref', 'order'];

/// §7.11's filter keys, in order.
const _smartlistFilterKeys = [
  'types',
  'lists',
  'stores',
  'categories',
  'tags',
  'priorities',
  'flagged',
];

/// §7.12's contact record keys, in D41 §3.1's order.
const _contactKeys = [
  'uid',
  'kind',
  'fn',
  'n',
  'nickname',
  'photo',
  'bday',
  'adr',
  'tel',
  'email',
  'org',
  'title',
  'role',
  'url',
  'note',
  'categories',
  'rev',
  'extra',
];

/// §7.5's appointment keys, in the order the three examples list them.
const _appointmentKeys = [
  'id',
  'title',
  'allDay',
  'start',
  'end',
  'description',
  'location',
  'recurrence',
  'exceptions',
];

/// §7.4's column keys: a condition column is `name, match, sort`, a manual
/// column `name, manual, order`; one list serves both.
const _kanbanColumnKeys = ['name', 'match', 'sort', 'manual', 'order'];

/// A list of item mappings, each ordered by [keys]; a non-list, or an item
/// that is not a mapping, passes through.
Object? _orderedItems(Object? items, List<String> keys) {
  if (items is! List) return items;
  return [
    for (final item in items)
      if (item is Map<Object?, Object?>)
        tomOrderedMapping(item, keys)
      else
        item,
  ];
}

/// An open mapping (§3.4 woneprp9): every key sorted by code point, with
/// [nested] applied to each value.
Object? _sortedMapping(Object? value, {Object? Function(Object?)? nested}) {
  if (value is! Map<Object?, Object?>) return value;
  return tomOrderedMapping(
    value,
    const [],
    nested: nested == null
        ? const {}
        : {
            for (final key in value.keys)
              if (key is String) key: nested,
          },
  );
}

Object? _canonicalKanbanColumns(Object? columns) {
  if (columns is! List) return columns;
  return [
    for (final column in columns)
      if (column is Map<Object?, Object?>)
        tomOrderedMapping(
          column,
          _kanbanColumnKeys,
          nested: {'match': (v) => _sortedMapping(v)},
        )
      else
        column,
  ];
}

/// §7.2: `columns, rows, cells`; a column is `key, width`, a row `key,
/// height`; `cells` is keyed by address and so sorts as an open mapping, and a
/// cell holds exactly one of `value`, `formula`, `$ref`.
Map<String, Object?> _canonicalSpreadsheetBody(Map<String, Object?> content) =>
    tomOrderedMapping(
      content,
      const ['columns', 'rows', 'cells'],
      nested: {
        'columns': (v) => _orderedItems(v, const ['key', 'width']),
        'rows': (v) => _orderedItems(v, const ['key', 'height']),
        'cells': (v) => _sortedMapping(
          v,
          nested: (cell) => cell is Map<Object?, Object?>
              ? tomOrderedMapping(cell, const ['value', 'formula', r'$ref'])
              : cell,
        ),
      },
    );

/// The D25 §10.2 key order for a `dataset` body, with §3.1's computed
/// properties withheld.
///
/// Two rules, applied in one pass because they read the same input — the body's
/// own `schema` list, which names the properties and says which of them are
/// derived:
///
/// * **Order.** §10.2 fixes `content` as `schema, records, source, views`;
///   the `schema` list in its listed order (it is the column order) with each
///   property definition's keys in [WebworkDatasetProperty.keyOrder]; the
///   `records` list **by `id`**, each record's keys `id` then the schema's
///   listed order; and the `views` list **by `id`**, each descriptor's keys in
///   [WebworkDatasetView.keyOrder]. D1 §3.4 rule 1
///   makes that normative rather than cosmetic: history diffing, change
///   detection and merge equality all compare fragments byte-wise, so a body
///   that re-keyed itself between two writers would read as an edit on every
///   save. Keys the schema does not name are emitted **sorted by code point**,
///   which is §3.4's woneprp9 rule for an open key set and is here for its
///   reason: a reader that does not know a key must still preserve it, and
///   insertion order would make the bytes depend on the order a writer happened
///   to learn it.
/// * **Withholding.** §3.1 says `formula` and `rollup` values are never
///   serialized — every load recomputes them. Done here, at the one place a
///   fragment is produced, for the same reason the password withholding above
///   is: the rule has to hold on every path that writes a fragment, including a
///   KDBX entry, a history snapshot and a merge comparison. Withheld rather
///   than rejected, so a body that acquired a stale computed value some other
///   way still saves — and saves *correctly*, which refusing it would not.
///
/// Total by construction. A body whose `schema` or `records` are not the shapes
/// §10.2 describes is passed through untouched: a wave-1 build must be able to
/// re-save a dataset it does not fully understand, and guessing at a malformed
/// one would turn a file it could have preserved into one it corrupted.
Map<String, Object?> _canonicalDatasetBody(Map<String, Object?> content) {
  const declaredOrder = ['schema', 'records', 'source', 'views'];
  final schema = content['schema'];
  if (schema != null && schema is! List) return content;

  final properties = <Map<Object?, Object?>>[
    for (final property in (schema as List? ?? const []))
      if (property is Map<Object?, Object?>) property,
  ];
  final names = <String>[
    for (final property in properties)
      if (property['name'] case final String name) name,
  ];
  final computed = <String>{
    for (final property in properties)
      if (property['type'] == 'formula' || property['type'] == 'rollup')
        if (property['name'] case final String name) name,
  };

  Object? canonicalSchema(Object? value) => value is! List
      ? value
      : [
          for (final property in value)
            if (property is Map<Object?, Object?>)
              WebworkDatasetProperty.canonicalMap(property)
            else
              property,
        ];

  Object? canonicalRecords(Object? records) {
    if (records is! List) return records;
    return tomSortedById([
      for (final record in records)
        if (record is Map<Object?, Object?>)
          _orderedRow(record, names: names, computed: computed)
        else
          record,
    ]);
  }

  Object? canonicalViews(Object? views) {
    if (views is! List) return views;
    return tomSortedById([
      for (final view in views)
        if (view is Map<Object?, Object?>)
          WebworkDatasetView.canonicalMap(view)
        else
          view,
    ]);
  }

  Object? valueOf(String key) => switch (key) {
    'schema' => canonicalSchema(content[key]),
    'records' => canonicalRecords(content[key]),
    'views' => canonicalViews(content[key]),
    _ => content[key],
  };

  return {
    for (final key in declaredOrder)
      if (content.containsKey(key)) key: valueOf(key),
    for (final key in tomSortedRemainder(content.keys, declaredOrder))
      key: content[key],
  };
}

/// One record row: `id`, then the schema's listed order, then whatever is left
/// — and never a computed property.
Map<String, Object?> _orderedRow(
  Map<Object?, Object?> record, {
  required List<String> names,
  required Set<String> computed,
}) {
  final row = <String, Object?>{
    for (final entry in record.entries)
      if (entry.key case final String key)
        if (!computed.contains(key)) key: entry.value,
  };
  return {
    if (row.containsKey('id'))
      'id': row['id'] is String
          ? webworkCanonicalSectionId(row['id']! as String)
          : row['id'],
    for (final name in names)
      if (name != 'id' && row.containsKey(name)) name: row[name],
    for (final key in tomSortedRemainder(row.keys, ['id', ...names]))
      key: row[key],
  };
}

/// Deep structural equality over plain maps / lists / scalars.
bool webworkDeepEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !webworkDeepEquals(a[key], b[key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!webworkDeepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
