// Section references: D1

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_core_sync/tom_core_sync.dart';

import '../model/change_event.dart';
import '../model/document.dart';
import '../model/format_version.dart';
import '../model/mutation.dart';
import '../model/office_passwords.dart';
import '../model/password_exclusion.dart';
import '../model/password_fields.dart';
import '../model/section.dart';
import '../yaml/section_codec.dart';
import '../model/user_message.dart';

/// How the keyed merge reads a section (D1 §8.3): by its UUID, by its
/// `updated` stamp, and by its canonical fragment.
///
/// Two versions of a section are the same exactly when their fragments are —
/// the fragment is the canonical serialization (§3.4), so comparing it is the
/// one comparison the bundle, the KDBX container and the merge all agree on.
class WebworkSectionRecordCodec implements TomRecordCodec<WebworkSection> {
  final WebworkSectionCodec codec;

  const WebworkSectionRecordCodec([this.codec = const WebworkSectionCodec()]);

  @override
  String idOf(WebworkSection record) => record.id;

  @override
  DateTime modifiedOf(WebworkSection record) => record.updated;

  @override
  Uint8List canonicalBytes(WebworkSection record) =>
      utf8.encode(codec.encode(record));
}

/// A conflict over a `(base, ours, theirs)` section triple **any caller**
/// holds — D5 S13: the merge view is not reserved to the merge that produced
/// the conflict. The kept version is what [webworkMergeDocuments] would have
/// kept: an edit beats a deletion, otherwise the newer `updated`, ours on a
/// tie.
TomMergeConflict<WebworkSection> webworkSectionConflict({
  required String sectionId,
  WebworkSection? base,
  required WebworkSection? ours,
  required WebworkSection? theirs,
}) => tomMergeConflictOf(
  key: sectionId,
  base: base,
  ours: ours,
  theirs: theirs,
  codec: const WebworkSectionRecordCodec(),
);

/// Result of a per-UUID document merge.
class WebworkMergeResult {
  final WebworkDocument merged;

  /// The two-sided divergences, each with both versions and the common
  /// ancestor — the D5 §5 view's three panes.
  final List<TomMergeConflict<WebworkSection>> conflicts;

  /// Losing conflict versions, keyed by section id — pass to
  /// `WebworkBundleStore.save(extraHistory: …)` so both sides stay
  /// recoverable from history.
  Map<String, WebworkSection> get losersForHistory => {
    for (final c in conflicts) c.key: ?c.loser,
  };

  const WebworkMergeResult({required this.merged, required this.conflicts});
}

/// Merges two divergent copies of the same document **per item id** — never
/// line-based — against their common ancestor [base] (D1 §8.3).
///
/// 1. **The unit is the item**: every section and every light item inline in
///    one (§3.7), keyed by id over the union of the three sides. A holder is
///    compared with each inline entry of its `children` replaced by the stub
///    `{id}`, so an edit to a light item is not an edit to its list, and
///    reordering a list is not an edit to its items. Absence is a version:
///    a deletion is a change like any other.
/// 2. **Field by field**: two edited versions of one item are compared per
///    top-level key of §3.1 and, inside `planning:`, `dependencies:`,
///    `links:`, `people:`, `mail:` and `workflow:`, per key of the group. A
///    field one side changed is taken from it; `body`, `children`,
///    `memberships` and `presentation` are taken whole, never inside, and so
///    is a reminder list and a repeat rule. `updated` is the newer side's and
///    `edited_by` follows it; `created` and `author` are the base's. A
///    foreign or password section is merged as a whole.
/// 3. **Conflicts**: a field both sides changed differently is auto-chosen
///    from the side with the newer `updated`, ours on a tie, and the other
///    side's whole version is the losing one, retained. A conflict of a light
///    item is recorded on its holder, whose losing version holds the item's.
///    A deletion never outranks an edit: the edit is kept silently, and a
///    light item kept so whose stub its holder no longer lists is put back at
///    the end of the holder's `children`.
/// 4. **Form follows the holder**: a stub writes an item inline, a reference
///    slot as a section of its own.
/// 5. **Derived values are never merged**: `blocking`, `parent` and the
///    computed item types are not in the records.
///
/// What is document-scoped rather than item-scoped is settled here:
/// preferences and the carried §8.4 records are taken **whole** from the
/// winning manifest (§5.7), the remembered office passwords (§6.8) section by
/// section with the winner's where both differ, and assets are the union of
/// both sides
/// (content-addressed, so they cannot conflict). Every surfaced conflict is
/// also stamped onto [WebworkMergeResult.merged] as a §8.4 record.
///
/// **Only copies of one document merge** (§8.3 rule 6). Different roots, or
/// `formatVersion`s of different majors, are refused with a
/// [TomMergeRefusedException] naming [locator] — before any item is compared.
WebworkMergeResult webworkMergeDocuments(
  WebworkDocument ours,
  WebworkDocument theirs, {
  required WebworkDocument base,
  WebworkSectionCodec codec = const WebworkSectionCodec(),
  String? locator,
}) {
  if (ours.rootId != theirs.rootId) {
    throw TomMergeRefusedException(
      'their root sections differ (${ours.rootId} and ${theirs.rootId}).',
      location: locator,
    );
  }
  // A malformed version is a format error, reported before any comparison.
  final oursVersion = WebworkFormatVersion.parse(
    ours.formatVersion,
    location: locator,
  );
  final theirsVersion = WebworkFormatVersion.parse(
    theirs.formatVersion,
    location: locator,
  );
  if (oursVersion.major != theirsVersion.major) {
    throw TomMergeRefusedException(
      'they are in different major format versions '
      '(${ours.formatVersion} and ${theirs.formatVersion}).',
      location: locator,
    );
  }

  final items = _ItemMerge(
    base: _itemsOf(base, codec),
    ours: _itemsOf(ours, codec),
    theirs: _itemsOf(theirs, codec),
  )..run();

  // Preferences have no id to merge by, so §5.7 takes the winning manifest's
  // block whole: a key-by-key blend could compose a permission set neither
  // side authored, which a narrowing-only model must not produce.
  final oursWins = ours.version >= theirs.version;
  final winner = oursWins ? ours : theirs;
  final merged =
      WebworkDocument(
          rootId: ours.rootId,
          formatVersion: ours.formatVersion,
          version: winner.version,
          preferences: winner.preferences.clone(),
        )
        // Content-addressed (D21 §3.1): the union cannot conflict, and the save's
        // §3.3 rule retires whatever the merged sections no longer reference.
        ..assets.adoptAll(ours.assets)
        ..assets.adoptAll(theirs.assets);
  for (final section in items.sections(codec)) {
    merged.adoptSection(section, origin: WebworkChangeOrigin.merge);
  }
  // §6.8: the remembered office passwords, section by section, the winner's
  // where both sides hold different ones; never lost to a merge.
  merged.adoptOfficePasswords(
    webworkMergeOfficePasswords(
      ours: ours.officePasswords,
      theirs: theirs.officePasswords,
      oursWins: oursWins,
    ),
    origin: WebworkChangeOrigin.merge,
  );

  final conflicts = [
    for (final MapEntry(key: holder, value: oursWon)
        in items.conflictedHolders.entries)
      _conflictOf(holder, oursWon, base, ours, theirs),
  ];
  // §8.4: the merged document itself remembers what is unsettled, so the
  // record reaches storage without a caller step to forget.
  for (final conflict in conflicts) {
    final loser = conflict.loser;
    if (loser == null) continue;
    merged.recordConflict(
      TomConflictRecord<WebworkSection>(
        key: conflict.key,
        retained: loser.clone(),
      ),
    );
  }
  // Records the winning manifest already carried are document-scoped and
  // taken whole (§5.7): a union would resurrect a record the winner
  // deliberately resolved. This round's own records are not overwritten.
  for (final record in winner.conflicts) {
    if (merged.conflictFor(record.key) != null) continue;
    if (!merged.sections.containsKey(record.key)) continue;
    merged.recordConflict(record.copyWith((s) => s.clone()));
  }

  return WebworkMergeResult(merged: merged, conflicts: conflicts);
}

/// The conflict of section [holder]: its three versions, the kept one the
/// side whose fields won.
TomMergeConflict<WebworkSection> _conflictOf(
  String holder,
  bool oursWon,
  WebworkDocument base,
  WebworkDocument ours,
  WebworkDocument theirs,
) {
  final o = ours.sections[holder];
  final t = theirs.sections[holder];
  final oursKept = (oursWon && o != null) || t == null;
  return TomMergeConflict<WebworkSection>(
    key: holder,
    base: base.sections[holder]?.clone(),
    ours: o,
    theirs: t,
    chosen: oursKept ? o! : t,
  );
}

/// One item as the merge sees it: its record with inline children stubbed,
/// where it lives, and, for a section, the section itself.
final class _Item {
  final String id;

  /// The record (§3.1), every inline `children` entry the stub `{id}`; for a
  /// foreign or password section, its fragment's mapping, compared whole.
  final Map<String, Object?> record;

  /// The section this item is inline in; null for a section.
  final String? holder;

  /// The section, when the item is one.
  final WebworkSection? section;

  _Item(this.id, this.record, {this.holder, this.section});

  bool get whole =>
      section != null &&
      (section!.isOpaque || webworkWithholdsPasswordContent(section!));
}

Map<String, _Item> _itemsOf(WebworkDocument doc, WebworkSectionCodec codec) {
  final items = <String, _Item>{};
  void inline(List<Object?> entries, String holder) {
    for (final entry in entries) {
      if (entry is! Map ||
          !entry.containsKey('id') ||
          entry.containsKey(r'$ref')) {
        continue;
      }
      final record = Map<String, Object?>.of(entry.cast<String, Object?>());
      final id = record['id']! as String;
      final children = record['children'];
      if (children is List) {
        inline(children, id);
        record['children'] = _stubbed(children);
      }
      items[id] = _Item(id, record, holder: holder);
    }
  }

  for (final section in doc.sections.values) {
    final record = Map<String, Object?>.of(codec.toMap(section));
    if (webworkWithholdsPasswordContent(section)) {
      // The secret is not in a fragment; its digest stands in for it, so an
      // edit to it is a change the merge sees.
      record['body'] = WebworkPasswordFields.of(section).fingerprint;
    }
    final children = record['children'];
    if (children is List && !section.isOpaque) {
      inline(children, section.id);
      record['children'] = _stubbed(children);
    }
    items[section.id] = _Item(section.id, record, section: section);
  }
  return items;
}

/// [children] with each inline entry replaced by its stub `{id}`.
List<Object?> _stubbed(List<Object?> children) => [
  for (final entry in children)
    if (entry is Map && entry.containsKey('id') && !entry.containsKey(r'$ref'))
      {'id': entry['id']}
    else
      entry,
];

/// The item fields that are mappings, merged key by key (§8.3 rule 2); every
/// other field is merged whole.
const _groups = {'people', 'mail'};

/// The run of one merge over three item sets.
final class _ItemMerge {
  final Map<String, _Item> base;
  final Map<String, _Item> ours;
  final Map<String, _Item> theirs;

  _ItemMerge({required this.base, required this.ours, required this.theirs});

  /// The merged record of each item that survives, by id.
  final Map<String, Map<String, Object?>> merged = {};

  /// The side each merged record came from — its form, and its section when
  /// it is one; ours when the fields were merged and ours is newer.
  final Map<String, _Item> origin = {};

  /// The items whose fields conflicted, with whether ours won.
  final Map<String, bool> _conflicted = {};

  /// Light items kept over a deletion, for rule 3's put-back.
  final Set<String> _kept = {};

  /// The sections that hold a conflict — a conflicted section, or the holder
  /// of a conflicted light item — with whether ours won it.
  Map<String, bool> get conflictedHolders => {
    for (final MapEntry(key: id, value: oursWon) in _conflicted.entries)
      _sectionOf(id) ?? id: oursWon,
  };

  String? _sectionOf(String id) {
    var at = origin[id];
    while (at != null && at.holder != null) {
      at = origin[at.holder!] ?? ours[at.holder!] ?? theirs[at.holder!];
    }
    return at?.id;
  }

  void run() {
    final ids = <String>{...ours.keys, ...theirs.keys, ...base.keys};
    for (final id in ids) {
      final b = base[id];
      final o = ours[id];
      final t = theirs[id];
      final same = _equal(o?.record, t?.record);
      if (same) {
        if (o != null) _take(id, o);
        continue;
      }
      final oursChanged = !_equal(o?.record, b?.record);
      final theirsChanged = !_equal(t?.record, b?.record);
      if (!theirsChanged) {
        if (o != null) _take(id, o);
        continue;
      }
      if (!oursChanged) {
        if (t != null) _take(id, t);
        continue;
      }
      // Both changed. A deletion never outranks an edit (rule 3).
      if (o == null || t == null) {
        final kept = (o ?? t)!;
        _take(id, kept);
        if (kept.holder != null) _kept.add(id);
        continue;
      }
      _mergeFields(id, b, o, t);
    }
    _putBack();
  }

  void _take(String id, _Item item) {
    merged[id] = item.record;
    origin[id] = item;
  }

  /// Rule 2: two edited versions, field by field.
  void _mergeFields(String id, _Item? b, _Item o, _Item t) {
    final oursNewer = !_updated(t.record).isAfter(_updated(o.record));
    if (o.whole || t.whole) {
      _take(id, oursNewer ? o : t);
      _conflicted[id] = oursNewer;
      return;
    }
    final baseRecord = b?.record ?? const <String, Object?>{};
    var conflict = false;
    Object? pick(Object? vb, Object? vo, Object? vt) {
      if (_equal(vo, vt)) return vo;
      if (_equal(vo, vb)) return vt;
      if (_equal(vt, vb)) return vo;
      conflict = true;
      return oursNewer ? vo : vt;
    }

    final result = <String, Object?>{};
    final keys = <String>{
      ...o.record.keys,
      ...t.record.keys,
      ...baseRecord.keys,
    };
    for (final key in keys) {
      final Object? value;
      switch (key) {
        case 'id':
          value = id;
        case 'created' || 'author':
          value = (b ?? (oursNewer ? o : t)).record[key];
        case 'updated' || 'edited_by':
          value = (oursNewer ? o : t).record[key];
        case _ when _groups.contains(key):
          final vb = _map(baseRecord[key]);
          final vo = _map(o.record[key]);
          final vt = _map(t.record[key]);
          final group = <String, Object?>{};
          for (final sub in <String>{...vo.keys, ...vt.keys, ...vb.keys}) {
            final v = pick(vb[sub], vo[sub], vt[sub]);
            if (v != null) group[sub] = v;
          }
          value = group.isEmpty ? null : group;
        default:
          value = pick(baseRecord[key], o.record[key], t.record[key]);
      }
      if (value != null) result[key] = value;
    }
    final winner = oursNewer ? o : t;
    merged[id] = {
      for (final key in WebworkSectionCodec.fieldOrder)
        if (result.containsKey(key)) key: result[key],
      for (final key in result.keys)
        if (!WebworkSectionCodec.fieldOrder.contains(key)) key: result[key],
    };
    origin[id] = winner;
    if (conflict) _conflicted[id] = oursNewer;
  }

  /// Rule 3: a light item kept over a deletion whose stub no holder lists
  /// any more goes back at the end of its holder's `children`.
  void _putBack() {
    final listed = <String>{
      for (final record in merged.values)
        if (record['children'] case final List children)
          for (final entry in children)
            if (entry is Map && entry.containsKey('id')) entry['id'] as String,
    };
    for (final id in _kept) {
      if (listed.contains(id)) continue;
      final holder = origin[id]!.holder!;
      final record = merged[holder];
      if (record == null) continue;
      merged[holder] = {
        ...record,
        'children': [
          ...(record['children'] as List? ?? const []),
          {'id': id},
        ],
      };
    }
  }

  /// The merged sections: every merged item a slot or the tree reaches as a
  /// section — rule 4, form follows the holder — with its stubs expanded to
  /// the inline records they name.
  Iterable<WebworkSection> sections(WebworkSectionCodec codec) sync* {
    final inlineIds = <String>{
      for (final record in merged.values)
        if (record['children'] case final List children)
          for (final entry in children)
            if (entry is Map &&
                entry.containsKey('id') &&
                !entry.containsKey(r'$ref'))
              entry['id'] as String,
    };
    for (final MapEntry(key: id, value: record) in merged.entries) {
      final from = origin[id]!;
      if (inlineIds.contains(id)) continue;
      if (from.section == null && from.holder != null) {
        // A light item no holder lists any more, its holder gone too: there
        // is nowhere for it to live, and no part of its own to write it to.
        continue;
      }
      if (from.whole || identical(record, from.record)) {
        final section = from.section;
        if (section != null && !_hasStubs(record)) {
          yield section.clone();
          continue;
        }
      }
      yield codec.fromMap(_expanded(record));
    }
  }

  bool _hasStubs(Map<String, Object?> record) {
    final children = record['children'];
    if (children is! List) return false;
    return children.any(
      (e) => e is Map && e.containsKey('id') && !e.containsKey(r'$ref'),
    );
  }

  /// [record] with each stub replaced by the merged inline record it names.
  Map<String, Object?> _expanded(Map<String, Object?> record) {
    final children = record['children'];
    if (children is! List) return record;
    return {
      ...record,
      'children': [
        for (final entry in children)
          if (entry is Map &&
              entry.containsKey('id') &&
              !entry.containsKey(r'$ref'))
            if (merged[entry['id']] case final Map<String, Object?> inline)
              _expanded(inline)
            else
              ...[]
          else
            entry,
      ],
    };
  }
}

DateTime _updated(Map<String, Object?> record) =>
    DateTime.tryParse('${record['updated']}') ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

Map<String, Object?> _map(Object? value) => value is Map
    ? {for (final e in value.entries) e.key.toString(): e.value}
    : const {};

bool _equal(Object? a, Object? b) => webworkDeepEquals(a, b);

/// Merges [theirs] into [ours] **in place** — the merge a document somebody
/// has open receives (D2 §7, §8.2).
///
/// [webworkMergeDocuments] computes the result as a value; this applies it to
/// [ours] through the mutation API as **one** composite group with origin
/// `merge` ([WebworkDocument.applyMerged]). So the open document stays the
/// same object: the shell keeps its undo history and every index its
/// subscription, each hears exactly the sections that changed, and one undo
/// restores the document as it was before the merge.
WebworkMergeResult webworkMergeInto(
  WebworkDocument ours,
  WebworkDocument theirs, {
  required WebworkDocument base,
  WebworkSectionCodec codec = const WebworkSectionCodec(),
  String? locator,
  ForgeText label = webworkMergeLabel,
}) {
  final result = webworkMergeDocuments(
    ours,
    theirs,
    base: base,
    codec: codec,
    locator: locator,
  );
  ours.applyMerged(result.merged, label: label);
  return result;
}
