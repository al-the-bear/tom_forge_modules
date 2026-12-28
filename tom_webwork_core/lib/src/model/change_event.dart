/// The document change stream (spec_core_model §8.2).
///
/// Every consumer — the search index, the TOC, dirty tracking, the UI — derives
/// from this one stream. There is no other change-propagation channel, which is
/// what lets a script run be indistinguishable from a sequence of human edits.
library;

enum WebworkChangeKind {
  added,
  removed,
  contentChanged,
  metaChanged,

  /// A child slot of the section was added, removed, moved or edited, or an
  /// inline item was added, removed or moved ([WebworkChangeEvent.itemId]
  /// names it).
  childrenChanged,

  /// An inline item's fields changed: [WebworkChangeEvent.itemId] names it,
  /// [WebworkChangeEvent.sectionId] the section whose part holds it. The
  /// same change on a section is [metaChanged].
  itemChanged,

  /// Preferences belong to the document, not to a section, so the event
  /// carries a null [WebworkChangeEvent.sectionId] and names the affected
  /// group instead. Indexes ignore it.
  preferencesChanged,

  /// A §8.4 conflict record was added or resolved.
  ///
  /// It carries the section it is anchored on, but **no section changed** — a
  /// record is the document's memory of an unsettled merge, not content. So
  /// indexes ignore it exactly as they ignore [preferencesChanged], while the
  /// shell's conflict queue listens for it.
  conflictsChanged,

  /// A file section's remembered office password was set, replaced or
  /// forgotten (format spec §6.8).
  ///
  /// It carries the file section, but **no section changed** — the password
  /// is the document's, kept beside the section, never its content. So
  /// indexes ignore it as they ignore [conflictsChanged].
  officePasswordsChanged,
}

enum WebworkChangeOrigin { user, undo, merge, load }

class WebworkChangeEvent {
  /// Null for [WebworkChangeKind.preferencesChanged], and only for that kind.
  /// [WebworkChangeKind.conflictsChanged] does carry one — a conflict is always
  /// anchored on a section — even though no section content changed, and so
  /// does [WebworkChangeKind.officePasswordsChanged] (the file section).
  final String? sectionId;

  /// The inline item the event is about, held in [sectionId]'s part; null
  /// when the event is about the section itself. Set on [WebworkChangeKind
  /// .itemChanged] and on a [WebworkChangeKind.childrenChanged] that added,
  /// removed or moved an inline item.
  final String? itemId;

  final WebworkChangeKind kind;
  final WebworkChangeOrigin origin;

  /// The preference group affected; set only for
  /// [WebworkChangeKind.preferencesChanged].
  final String? group;

  const WebworkChangeEvent({
    required this.kind,
    required this.origin,
    this.sectionId,
    this.itemId,
    this.group,
  });

  /// Whether an incremental index should look at this event at all — i.e.
  /// whether some section's content or structure actually changed. Neither
  /// document-scoped kind changes a section, so there is nothing to reindex.
  bool get isSectionScoped =>
      kind != WebworkChangeKind.preferencesChanged &&
      kind != WebworkChangeKind.conflictsChanged &&
      kind != WebworkChangeKind.officePasswordsChanged;

  @override
  String toString() =>
      'WebworkChangeEvent(${kind.name}, origin: ${origin.name}'
      '${sectionId == null ? '' : ', section: $sectionId'}'
      '${itemId == null ? '' : ', item: $itemId'}'
      '${group == null ? '' : ', group: $group'})';
}
