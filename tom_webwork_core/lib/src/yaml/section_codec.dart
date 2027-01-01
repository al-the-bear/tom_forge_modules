import 'package:meta/meta.dart';
import 'package:tom_document_format/tom_document_format.dart';

import '../model/errors.dart';
import '../model/password_exclusion.dart';
import '../model/ref.dart';
import '../model/section.dart';

import 'item_fragment.dart';

/// Section ↔ YAML fragment codec (D1 §3, format 2.0).
///
/// A section's fragment is its item in the todo model's flat form
/// (`TomItem.toMap`, D1 §3.1) — the form a workspace todo file holds — with its
/// `body_type` and body, how it is shown, and its `children` (reference slots
/// and the light items at home in it, inline, D1 §3.7) in their places of that
/// form. The same fragment is the bundle section file and the KDBX entry's
/// `webwork.content` (D1 §2.4).
class WebworkSectionCodec {
  const WebworkSectionCodec();

  /// The map-level codec of record (`tom_document_format`).
  static const _format = TomFragmentCodec();

  /// Canonical map form of a section (what the YAML fragment contains), keys
  /// in [fieldOrder] (D1 §3.4 rule 1): history diffing and merge equality
  /// compare fragments byte-wise, so a reordering is a spurious change.
  ///
  /// A **password section** is reduced to what D1 §3.9 lets it carry — `id`,
  /// `item_types`, `title`, `categories`, the stamps and its `body_type` — and
  /// never its
  /// body: its secrets live in native KDBX fields (D1 §7.6), and "never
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

  /// The keys of a `children` reference slot, in order (D1 §3.2) — the table
  /// the conformance suites hold [WebworkChild]'s emission to.
  @visibleForTesting
  static const List<String> childFieldOrder = [r'$ref', 'embedded', 'alias'];

  /// The designated block-scalar key of the `script` body (D33 §2.3).
  static const List<String> scriptSourcePath =
      TomFragmentCodec.scriptSourcePath;

  /// [section]'s body as the fragment writes it, or null when there is none:
  /// a vendor type's mapping in the order D1 §3.4 rule 1 requires of it
  /// (D1 §7), a text type's string, nothing for a plain container.
  ///
  /// Each body-bearing type has its D1 §7 list here: known keys in the listed
  /// order, then anything the list does not name **sorted by code point**
  /// (D1 §3.4's rule — a reader that does not know a key must still
  /// preserve it, and insertion order would make the bytes depend on the
  /// order a writer happened to learn it). The same rule orders the item
  /// mappings D1 §7 lists beneath a body and sorts the open mappings (`cells`,
  /// a mindmap's `layout`, a column's `match`). `richtext.blocks` is the
  /// dialect's own list and is left opaque, as D1 §7.1 says.
  ///
  /// Total by construction: a value that is not the shape its schema
  /// describes is passed through untouched, so a build re-saves a section it
  /// does not fully understand rather than corrupting one it could have
  /// preserved. An empty mapping is no body (D1 §3.1 field 20).
  Object? _canonicalBody(WebworkSection section) {
    if (section.type.isText) {
      final text = section.content[WebworkTextBody.key];
      return text is String && text.isNotEmpty ? text : null;
    }
    // A password body is never written (D1 §7.6); a foreign one is held in its
    // fragment, which [toMap] answers from before a body is read. Every
    // other type's canonical form is the format package's, the one codec of
    // record a Forge adapter writes the same body with.
    final bodyType = section.bodyType;
    return switch (section.type) {
      WebworkBodyKind.password || WebworkBodyKind.foreign => null,
      _ when bodyType == null => null,
      _ => _format.canonicalBody(bodyType, section.content),
    };
  }

  /// Serializes a section to its canonical YAML fragment.
  ///
  /// The designated block-scalar keys of D1 §3.4 rule 4 are written as literal
  /// block scalars ([emit]); every other string follows rule 4.
  ///
  /// A foreign section (D6 §1) encodes to the fragment it was read from, byte
  /// for byte — the format-compatibility half of extensibility: a section of
  /// a type this build does not know survives a load and a save unchanged.
  String encode(WebworkSection section) =>
      section.isOpaque ? section.opaqueFragment ?? '' : emit(toMap(section));

  /// [record] — a fragment's mapping, [toMap]'s form — as YAML, with the
  /// designated block-scalar keys of D1 §3.4 rule 4 written as literal blocks:
  /// `description` and `notes` of the record and of every light item inline
  /// in it, when they hold a line break; a text body, when it holds one; and
  /// the `script` body's `source` whenever it is not empty.
  String emit(Map<String, Object?> record) => _format.emit(record);

  /// [encode], verified against the D1 §3.4 round-trip requirement: the
  /// fragment is decoded and re-encoded, and a fragment whose bytes do not
  /// survive is refused with a [WebworkFormatException] naming the section and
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
        'the fragment of section ${section.id} does not survive the D1 §3.4 '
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
    try {
      return _format.decodeMap(yamlText);
    } on TomDocumentBlockScalarTabException catch (e) {
      throw WebworkBlockScalarTabException(
        e.line,
        parserMessage: e.parserMessage,
      );
    } on TomDocumentFormatException catch (e) {
      throw WebworkFormatException(e.message, sectionId: e.sectionId);
    }
  }

  /// Builds a section from its decoded fragment.
  ///
  /// UUID-shaped ids come back in canonical lower case (D1 §2.3), the id and
  /// every `$ref` alike. A fragment that lacks a required field (`id`,
  /// `created`, `updated`), holds a key D1 §3.1 does not define or a field of
  /// the wrong shape, carries a `$ref` that breaks the D1 §4.1 grammar, or
  /// gives a light item a body is rejected with a [WebworkFormatException]
  /// naming the section (D2 §8.3). The container is not known here; the store
  /// that read the fragment adds it ([WebworkFormatException.at]).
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
        'a journal holds no "children": its entries are memberships (D1 §7.9)',
      );
    }
    // D1 §3.9: a reader ignores on a password section what a writer drops.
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

  /// D1 §3.1 field 13, checked against its one rule and nothing else: a scheme,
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

/// The item keys a password section's fragment carries (D1 §3.9).
const Set<String> _passwordRecordKeys = {
  'id',
  'item_types',
  'title',
  'categories',
  'created',
  'updated',
};

/// The string under [key], or the D2 §8.3 rejection naming the field.
String _requiredString(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is String) return value;
  throw WebworkFormatException('fragment has no string "$key" field');
}

/// [ref] parsed, or the D1 §4.1 rejection of the fragment holding it.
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
@visibleForTesting
int? webworkBlockScalarTabLine(String text) =>
    tomDocumentBlockScalarTabLine(text);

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
