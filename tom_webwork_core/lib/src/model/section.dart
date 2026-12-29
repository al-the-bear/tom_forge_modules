import 'package:tom_document_format/tom_document_format.dart';
import 'package:meta/meta.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'document.dart';
import '../yaml/section_codec.dart' show webworkDeepEquals;
import 'ref.dart';

/// What a section's body is, derived from its `body_type` (format spec §3.6).
///
/// The file holds only the MIME type; the kind is the in-memory dispatch key,
/// an enum so that every table keyed on it — codecs, projections, extractors,
/// extraction targets, appliers, views — has to answer for every kind at
/// compile time. Each Webwork vendor type is one member with its MIME type in
/// [bodyType]; [container] is an item with `children` and no body; [foreign]
/// is any other MIME type — a registered type no editor takes, or a vendor type
/// a later format added — kept byte for byte and never edited (D6 §1, D1 §2.2).
///
/// The member names are the spec's short names (§7: `richtext`, `md`, `list`,
/// …), which the DOM and the agent tools show.
enum WebworkBodyKind {
  richtext(WebworkBodyTypes.richtext),
  md(WebworkBodyTypes.markdown),
  spreadsheet(WebworkBodyTypes.spreadsheet),
  list(WebworkBodyTypes.list),
  kanban(WebworkBodyTypes.kanban),
  calendar(WebworkBodyTypes.calendar),
  password(WebworkBodyTypes.password),
  dataset(WebworkBodyTypes.dataset),
  script(WebworkBodyTypes.script),
  journal(WebworkBodyTypes.journal),
  mindmap(WebworkBodyTypes.mindmap),
  smartlist(WebworkBodyTypes.smartlist),
  contacts(WebworkBodyTypes.contacts),

  /// An item with `children` and no body (format 1's `container`).
  container(null),

  /// A body type this build has no kind for — kept verbatim (D6 §1).
  foreign(null);

  const WebworkBodyKind(this.bodyType);

  /// The MIME type written as `body_type`; null for [container] and
  /// [foreign] (a foreign section keeps the type it was read with).
  final String? bodyType;

  static WebworkBodyKind parse(String name) =>
      tryParse(name) ??
      (throw FormatException('Unknown webwork body kind: "$name"'));

  /// The kind named by its short [name], or null when none has that name.
  ///
  /// Never [foreign]: that member names the *absence* of a known kind.
  static WebworkBodyKind? tryParse(String name) {
    for (final value in authorable) {
      if (value.name == name) return value;
    }
    return null;
  }

  /// The kind of an item whose `body_type` is [bodyType]: [container] when
  /// there is none, the vendor kind when Webwork knows it, else [foreign].
  static WebworkBodyKind ofBodyType(String? bodyType) {
    if (bodyType == null) return container;
    for (final value in values) {
      if (value.bodyType == bodyType) return value;
    }
    return foreign;
  }

  /// Every kind but [foreign], in the spec's order: what a type picker, a
  /// filter or an agent tool offers. A foreign section can be loaded, shown,
  /// moved and saved; it can never be made.
  static List<WebworkBodyKind> get authorable => [
    for (final value in values)
      if (value != foreign) value,
  ];

  /// Whether the body is a text (a `text/*` type, §3.6): a string, written as
  /// a block scalar.
  bool get isText => bodyType != null && bodyType!.startsWith('text/');
}

/// The MIME types Webwork writes itself (format spec §3.6, D2 §2.1).
///
/// A body type is a string, not an enum, in the file: a foreign or a later
/// type is a valid value. [WebworkBodyKind] is the in-memory dispatch key
/// derived from it.
abstract final class WebworkBodyTypes {
  static const String richtext = TomDocumentBodyTypes.richtext;
  static const String markdown = TomDocumentBodyTypes.markdown;
  static const String spreadsheet = TomDocumentBodyTypes.spreadsheet;
  static const String list = TomDocumentBodyTypes.list;
  static const String kanban = TomDocumentBodyTypes.kanban;
  static const String calendar = TomDocumentBodyTypes.calendar;
  static const String password = TomDocumentBodyTypes.password;
  static const String dataset = TomDocumentBodyTypes.dataset;
  static const String script = TomDocumentBodyTypes.script;
  static const String journal = TomDocumentBodyTypes.journal;
  static const String mindmap = TomDocumentBodyTypes.mindmap;
  static const String smartlist = TomDocumentBodyTypes.smartlist;
  static const String contacts = TomDocumentBodyTypes.contacts;

  /// Whether [bodyType] is a text type (`text/*`): its body is a string.
  static bool isText(String bodyType) => TomDocumentBodyTypes.isText(bodyType);
}

/// The in-memory body of a foreign section (D6 §1): the `body_type` it was
/// read with and the fragment it was read from, verbatim.
///
/// Held in [WebworkSection.content] rather than in a field of its own so that
/// everything that already carries a section's state — the §7 inverses, a
/// merge, a clone, a §9 conversion — carries an opaque section's without being
/// told it exists. Never written as such: the section codec writes
/// [fragmentKey]'s value back as the fragment, byte for byte.
abstract final class WebworkOpaqueBody {
  /// The stored `body_type` this build has no kind for.
  static const String typeKey = 'bodyType';

  /// The fragment text the section was read from.
  static const String fragmentKey = 'fragment';

  /// The body of a foreign section of [typeName] read from [fragment].
  static Map<String, Object?> of(String typeName, String fragment) => {
    typeKey: typeName,
    fragmentKey: fragment,
  };
}

/// One entry of a section's ordered `children` (format spec §3.2): a
/// **reference slot** naming a section, optionally marked as embedded and
/// optionally carrying a display alias, or an **inline light item** at home
/// in this section (§3.7).
///
/// Embedded slots were extracted out of the host's own content ("extract to
/// embedded section") and render inline; other slots are ordinary
/// sub-sections / transclusions. An inline item's [ref] names its own id in
/// this document (`#<id>`), the reference a grown copy of it would get, so a
/// walk over [ref]s that skips [isInline] entries sees only sections.
class WebworkChild {
  final WebworkRef ref;
  final bool embedded;

  /// Wikilink-style display label for this slot (§3.2, D26).
  ///
  /// Purely presentational, and deliberately **per slot** rather than per
  /// target: the same section may be referenced under different names from
  /// different places, so this cannot live on the section it points at. It
  /// never participates in resolution or identity — [ref] alone does that.
  final String? alias;

  final TomItem? _item;

  const WebworkChild({required this.ref, this.embedded = false, this.alias})
    : _item = null;

  /// A plain reference slot naming the section [sectionId] of the same
  /// document — the factory a consumer builds a slot with (seam S2).
  WebworkChild.slot(String sectionId)
    : ref = WebworkRef.section(sectionId),
      embedded = false,
      alias = null,
      _item = null;

  /// An inline light item: a copy of [item] is held, and [item] hands out a
  /// copy again, so the record can only change through the holder's
  /// children (seam S8).
  WebworkChild.inline(TomItem item)
    : ref = WebworkRef.section(item.id),
      embedded = false,
      alias = null,
      _item = webworkLightItem(item);

  /// Whether this entry is an inline light item rather than a slot.
  bool get isInline => _item != null;

  /// The inline light item, a copy; null for a slot.
  TomItem? get item => _item == null ? null : webworkLightItem(_item);

  /// The slot with [newRef]; an inline item is returned as it is — its ref
  /// is its own id and never relocates.
  WebworkChild withRef(WebworkRef newRef) => isInline
      ? this
      : WebworkChild(ref: newRef, embedded: embedded, alias: alias);

  /// This entry as the item model holds it.
  TomItemChild toItemChild() => isInline
      ? TomItemInline(webworkLightItem(_item!))
      : TomItemSlot(ref: ref.encode(), embedded: embedded, alias: alias);

  @override
  bool operator ==(Object other) {
    if (other is! WebworkChild) return false;
    if (isInline || other.isInline) {
      return isInline &&
          other.isInline &&
          webworkSameItemRecord(_item!, other._item!);
    }
    return other.ref == ref &&
        other.embedded == embedded &&
        other.alias == alias;
  }

  @override
  int get hashCode => isInline
      ? Object.hash('inline', _item!.id)
      : Object.hash(ref, embedded, alias);
}

/// A copy of [item] as a light item is held (format spec §3.7): no body, no
/// body type and no presentation — those make an item a section — and no
/// computed item types, which are never stored (§3.1).
TomItem webworkLightItem(TomItem item) {
  final copy = item.copy();
  copy.bodyType = null;
  copy.body = null;
  copy.presentation = null;
  copy.itemTypes = [
    for (final t in copy.itemTypes)
      if (TomItemType.tryWire(t)?.computed != true) t,
  ];
  return copy;
}

/// A copy of [item] under [id] — every other field as it is.
TomItem webworkItemWithId(TomItem item, String id) =>
    TomItem.fromMap({...item.toMap(), 'id': id});

/// Whether [a] and [b] hold the same item fields a section takes from its
/// record ([WebworkSection.applyRecord]): everything but the id, headline,
/// categories, stamps, body, presentation, template, source and children.
bool webworkSameItemFields(TomItem a, TomItem b) {
  Map<String, Object?> fields(TomItem item) {
    final map = Map<String, Object?>.of(item.toMap());
    for (final key in _sectionStatedKeys) {
      map.remove(key);
    }
    return map;
  }

  return webworkDeepEquals(fields(a), fields(b));
}

/// The flat keys of `TomItem.toMap` a section states itself rather than
/// takes from its record.
const _sectionStatedKeys = {
  'id',
  'ref',
  'title',
  'headline',
  'categories',
  'created',
  'updated',
  'body_type',
  'body',
  'presentation',
  'template',
  'source',
  'children',
  'blocking',
};

/// Whether [a] and [b] are the same record field by field — `TomItem`'s own
/// equality compares only its id, headline, status and due date.
bool webworkSameItemRecord(TomItem a, TomItem b) =>
    webworkDeepEquals(a.toMap(), b.toMap());

/// The aspect ratios a presentation deck can declare (§3.1 field 9, D22).
///
/// Carries an explicit [wire] name because the format's values (`16:9`) are
/// not Dart identifiers.
enum WebworkDeckAspect {
  sixteenNine('16:9'),
  fourThree('4:3');

  const WebworkDeckAspect(this.wire);

  final String wire;

  static WebworkDeckAspect parse(String value) => values.firstWhere(
    (v) => v.wire == value,
    orElse: () => throw FormatException('Unknown deck aspect: "$value"'),
  );
}

/// The slide layouts a presentation section can declare (§3.1 field 9, D22).
enum WebworkSlideLayout { title, bullets, image, quote, blank }

/// Which pages of the D5 §8 hierarchy a deck turns into slides (D22).
enum WebworkDeckFilter { all, slides }

/// Slide/deck presentation metadata — §3.1 field 9 (D22).
///
/// Modelled as a value type rather than a loose map because §3.1 closes the
/// key set at nine and §3.4 fixes their emission order: a class makes both
/// structural instead of leaving the codec to remember a list. Absent for
/// ordinary sections, and **never** present on a `password` section.
class WebworkPresentation {
  /// This section starts a slide.
  final bool? slide;
  final WebworkSlideLayout? layout;

  /// A built-in template token, a `#RRGGBB` colour, or an asset id (D22 §6).
  final String? background;

  /// Presenter notes — shown in the presenter view, never on the slide.
  final String? notes;

  /// This section is the root of a deck.
  final bool? deck;
  final WebworkDeckAspect? aspect;
  final WebworkDeckFilter? filter;

  /// A list's colour, `#RRGGBB` in upper-case hex (format spec §7.3).
  final String? colour;

  /// A list's icon, a name from the shell's icon set, kept verbatim when
  /// unknown (format spec §7.3).
  final String? icon;

  const WebworkPresentation({
    this.slide,
    this.layout,
    this.background,
    this.notes,
    this.deck,
    this.aspect,
    this.filter,
    this.colour,
    this.icon,
  });

  /// True when no key is set — §3.1 omits the whole field rather than
  /// serializing an empty mapping, so the codec asks this before emitting.
  bool get isEmpty =>
      slide == null &&
      layout == null &&
      background == null &&
      notes == null &&
      deck == null &&
      aspect == null &&
      filter == null &&
      colour == null &&
      icon == null;

  /// The canonical fragment mapping, keys in §3.4 order.
  Map<String, Object?> toMap() => {
    if (slide != null) 'slide': slide,
    if (layout != null) 'layout': layout!.name,
    if (background != null) 'background': background,
    if (notes != null) 'notes': notes,
    if (deck != null) 'deck': deck,
    if (aspect != null) 'aspect': aspect!.wire,
    if (filter != null) 'filter': filter!.name,
    if (colour != null) 'colour': colour,
    if (icon != null) 'icon': icon,
  };

  static WebworkPresentation fromMap(
    Map<String, Object?> map,
  ) => WebworkPresentation(
    slide: map['slide'] as bool?,
    layout: map['layout'] == null
        ? null
        : WebworkSlideLayout.values.firstWhere((v) => v.name == map['layout']),
    background: map['background'] as String?,
    notes: map['notes'] as String?,
    deck: map['deck'] as bool?,
    aspect: map['aspect'] == null
        ? null
        : WebworkDeckAspect.parse(map['aspect'] as String),
    filter: map['filter'] == null
        ? null
        : WebworkDeckFilter.values.firstWhere((v) => v.name == map['filter']),
    colour: map['colour'] as String?,
    icon: map['icon'] as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is WebworkPresentation &&
      other.slide == slide &&
      other.layout == layout &&
      other.background == background &&
      other.notes == notes &&
      other.deck == deck &&
      other.aspect == aspect &&
      other.filter == filter &&
      other.colour == colour &&
      other.icon == icon;

  @override
  int get hashCode => Object.hash(
    slide,
    layout,
    background,
    notes,
    deck,
    aspect,
    filter,
    colour,
    icon,
  );
}

/// One section = one part (one bundle file / one KDBX entry): an item
/// (D2 §2.1, `TomItem`) with a part of its own.
///
/// Identity is the stable [id] — never the headline or the filename.
///
/// **Every field of the item is read-only from here.** `TomItem`'s fields are
/// public and mutable; a section overrides each of them so that reading hands
/// out a copy or an unmodifiable view and writing throws. The D2 §2.3 mutation
/// API on [WebworkDocument] is the one write path (seam S8): it is what emits
/// the §8.2 event, bumps [updated], marks the document dirty and produces the
/// per-step inverse §7 composes. The `apply*` members below are that API's
/// hand — `@internal` so a consumer outside `tom_webwork_core` cannot reach
/// them, and audited by `tool/package_seams.dart` so no file *inside* core can
/// either, bar the two the mutation API lives in.
///
/// The read-only-ness is structural rather than advisory: a second write path
/// fails loudly at the point it is written instead of silently diverging from
/// the change stream.
class WebworkSection extends TomItem {
  /// [record] carries the item's other fields (format spec §3.1: the
  /// `planning:` and `dependencies:` groups, `summary`, `description`,
  /// `tags`, people, links, the extensions …); its id, headline, categories,
  /// stamps, presentation, template, source and container are ignored — the
  /// named parameters state them. A section is not a todo unless its record
  /// says so: without one, [status] is [TomTodoStatus.none] and [itemTypes]
  /// is empty.
  WebworkSection({
    required super.id,
    required String headline,
    required WebworkBodyKind type,
    List<String>? categories,
    Map<String, Object?>? content,
    List<WebworkChild>? children,
    DateTime? created,
    DateTime? updated,
    WebworkPresentation? presentation,
    super.template = false,
    String? source,
    TomItem? record,
  }) : _type = type,
       _content = webworkFreezeMap(content ?? const {}),
       _children = List.unmodifiable(children ?? const []),
       super(
         headline: headline,
         itemTypes: const [],
         status: TomTodoStatus.none,
         categories: categories ?? const [],
         created: (created ?? DateTime.now()).toUtc(),
         updated: (updated ?? created ?? DateTime.now()).toUtc(),
         presentation: presentation == null || presentation.isEmpty
             ? null
             : presentation.toMap(),
         source: webworkCheckSectionSource(source),
       ) {
    if (record != null) _adoptRecord(record);
  }

  /// The document that owns this section, or null while it is still a draft.
  ///
  /// A section belongs to exactly one document — `WebworkDocument.sections` is
  /// that ownership map — so this back-pointer names a fact the model already
  /// has rather than adding one. It is what lets a caller holding only a
  /// section reach the mutation API (the six codec `store*InSection` wrappers,
  /// `WebworkItemIndex`'s write-through, the content editors) without every
  /// one of them being re-plumbed to carry a document it has no other use for.
  WebworkDocument? get document => _document;
  WebworkDocument? _document;

  /// What the body is (format spec §3.6) — the in-memory key the `body_type`
  /// is read into.
  WebworkBodyKind get type => _type;
  WebworkBodyKind _type;

  /// The kind's short name, or, for a foreign section, the `body_type` it was
  /// read with (D6 §1).
  String get typeName => _type == WebworkBodyKind.foreign
      ? (_content[WebworkOpaqueBody.typeKey] as String? ?? '')
      : _type.name;

  /// Whether this is an opaque section: one whose body type this build has no
  /// kind for, kept verbatim and never edited (D6 §1).
  bool get isOpaque => _type == WebworkBodyKind.foreign;

  /// An opaque section's stored fragment, verbatim; null for every other.
  String? get opaqueFragment =>
      isOpaque ? _content[WebworkOpaqueBody.fragmentKey] as String? : null;

  /// The body as the content packages read it: the vendor type's mapping
  /// (format spec §7), `{text: …}` for a text type ([WebworkTextBody]), the
  /// read fragment for a foreign one ([WebworkOpaqueBody]). For a
  /// [WebworkBodyKind.password] section it holds `username` / `password` /
  /// `url` / `notes`, mapped onto native KDBX fields and never serialized.
  ///
  /// **Deeply unmodifiable** — write through `WebworkDocument.updateContent`.
  Map<String, Object?> get content => _content;
  Map<String, Object?> _content;

  /// Unmodifiable — write through the document's child-slot operations.
  List<WebworkChild> get children => _children;
  List<WebworkChild> _children;

  /// The slide/deck and list presentation (§3.1 field 21) as a value; null
  /// for an ordinary section, and always on a password section.
  WebworkPresentation? get presentationView {
    final map = super.presentation;
    return map == null ? null : WebworkPresentation.fromMap(map);
  }

  /// Deep copy. The section's own parts are frozen and replaced wholesale by
  /// every mutation, so sharing them is safe; the item fields are copied.
  ///
  /// The copy is **unowned** — a clone is a draft until some document adopts
  /// it, which is what makes "one document owns a section" enforceable.
  WebworkSection clone() => WebworkSection(
    id: id,
    headline: headline,
    type: _type,
    categories: categories,
    content: _content,
    children: _children,
    created: created,
    updated: updated,
    presentation: presentationView,
    template: template,
    source: source,
    record: this,
  );

  // ── identity ────────────────────────────────────────────────────────────

  /// A section is an entity: two sections are equal only when they are the
  /// same object, whatever their fields say (`TomItem` compares values).
  @override
  bool operator ==(Object other) => identical(this, other);

  @override
  int get hashCode => identityHashCode(this);

  // ── the item's fields, read-only (seam S8) ──────────────────────────────

  static Never _readOnly(String field) => throw UnsupportedError(
    'WebworkSection.$field is written through the document\'s mutation API '
    '(D2 §2.3), never directly.',
  );

  @override
  String? get ref => null;
  @override
  set ref(String? value) => _readOnly('ref');
  @override
  List<String> get itemTypes => List.unmodifiable(super.itemTypes);
  @override
  set itemTypes(List<String> value) => _readOnly('itemTypes');
  @override
  set headline(String value) => _readOnly('headline');
  @override
  set summary(String? value) => _readOnly('summary');
  @override
  set description(String? value) => _readOnly('description');
  @override
  List<String> get categories => List.unmodifiable(super.categories);
  @override
  set categories(List<String> value) => _readOnly('categories');
  @override
  List<String> get tags => List.unmodifiable(super.tags);
  @override
  set tags(List<String> value) => _readOnly('tags');
  @override
  set status(TomTodoStatus value) => _readOnly('status');
  @override
  set priority(TomTodoPriority? value) => _readOnly('priority');
  @override
  set flag(bool value) => _readOnly('flag');
  @override
  set start(DateTime? value) => _readOnly('start');
  @override
  set due(DateTime? value) => _readOnly('due');
  @override
  set estimate(String? value) => _readOnly('estimate');
  @override
  List<TomItemReminder> get reminders => List.unmodifiable(super.reminders);
  @override
  set reminders(List<TomItemReminder> value) => _readOnly('reminders');
  @override
  TomTodoRepeat? get repeat => super.repeat?.copy();
  @override
  set repeat(TomTodoRepeat? value) => _readOnly('repeat');
  @override
  set nextRepeat(String? value) => _readOnly('nextRepeat');
  @override
  set repeatCount(int? value) => _readOnly('repeatCount');
  @override
  TomTodoRepeat? get remind => super.remind?.copy();
  @override
  set remind(TomTodoRepeat? value) => _readOnly('remind');
  @override
  set nextRemind(String? value) => _readOnly('nextRemind');
  @override
  set remindCount(int? value) => _readOnly('remindCount');
  @override
  set completedDate(DateTime? value) => _readOnly('completedDate');
  @override
  set completedBy(String? value) => _readOnly('completedBy');
  @override
  List<String> get dependencies => List.unmodifiable(super.dependencies);
  @override
  set dependencies(List<String> value) => _readOnly('dependencies');
  @override
  List<String> get blockedBy => List.unmodifiable(super.blockedBy);
  @override
  set blockedBy(List<String> value) => _readOnly('blockedBy');
  @override
  List<String> get blocking => List.unmodifiable(super.blocking);
  @override
  set blocking(List<String> value) => _readOnly('blocking');
  @override
  List<String> get blockedUntil => List.unmodifiable(super.blockedUntil);
  @override
  set blockedUntil(List<String> value) => _readOnly('blockedUntil');
  @override
  List<String> get comprisedOf => List.unmodifiable(super.comprisedOf);
  @override
  set comprisedOf(List<String> value) => _readOnly('comprisedOf');
  @override
  List<TomItemAddress> get assignees => List.unmodifiable(super.assignees);
  @override
  set assignees(List<TomItemAddress> value) => _readOnly('assignees');
  @override
  List<TomItemMembership> get memberships =>
      List.unmodifiable(super.memberships);
  @override
  set memberships(List<TomItemMembership> value) => _readOnly('memberships');
  @override
  TomItemLinks get links => super.links.copy();
  @override
  set links(TomItemLinks value) => _readOnly('links');
  @override
  set source(String? value) => _readOnly('source');
  @override
  set notes(String? value) => _readOnly('notes');
  @override
  DateTime get created => super.created!;
  @override
  set created(DateTime? value) => _readOnly('created');
  @override
  DateTime get updated => super.updated!;
  @override
  set updated(DateTime? value) => _readOnly('updated');
  @override
  set author(String? value) => _readOnly('author');
  @override
  set editedBy(String? value) => _readOnly('editedBy');

  /// The MIME type (format spec §3.6): the kind's, or the one a foreign
  /// section was read with; null for a plain container.
  @override
  String? get bodyType => _type == WebworkBodyKind.foreign
      ? _content[WebworkOpaqueBody.typeKey] as String?
      : _type.bodyType;
  @override
  set bodyType(String? value) => _readOnly('bodyType');

  /// The body as the item record holds it: the text for a text type, the
  /// mapping for a vendor type, null for a plain container. A foreign body is
  /// held in its fragment ([opaqueFragment]).
  @override
  Object? get body => switch (_type) {
    WebworkBodyKind.container => null,
    WebworkBodyKind.foreign => null,
    _ when _type.isText => _content[WebworkTextBody.key],
    _ => _content,
  };
  @override
  set body(Object? value) => _readOnly('body');
  @override
  Map<String, Object?>? get presentation {
    final map = super.presentation;
    return map == null ? null : Map.unmodifiable(map);
  }

  @override
  set presentation(Map<String, Object?>? value) => _readOnly('presentation');
  @override
  set template(bool value) => _readOnly('template');

  /// The children as the item model holds them (D1 §3.2): reference slots
  /// and inline light items, derived from [children]; null when there are
  /// none.
  @override
  TomItemContainer? get container => _children.isEmpty
      ? null
      : TomItemContainer(
          children: [for (final c in _children) c.toItemChild()],
        );
  @override
  set container(TomItemContainer? value) => _readOnly('container');
  @override
  TomItemPeople? get people => super.people?.copy();
  @override
  set people(TomItemPeople? value) => _readOnly('people');
  @override
  TomItemMail? get mail => super.mail?.copy();
  @override
  set mail(TomItemMail? value) => _readOnly('mail');
  @override
  TomItemIssue? get issue => super.issue?.copy();
  @override
  set issue(TomItemIssue? value) => _readOnly('issue');
  @override
  TomItemWorkflow? get workflow => super.workflow?.copy();
  @override
  set workflow(TomItemWorkflow? value) => _readOnly('workflow');

  /// Copies the fields of [record] a section takes from it — everything but
  /// what the constructor states (see its doc).
  void _adoptRecord(TomItem record) {
    super.itemTypes = [
      for (final t in record.itemTypes)
        if (TomItemType.tryWire(t)?.computed != true) t,
    ];
    super.summary = record.summary;
    super.description = record.description;
    super.tags = List.of(record.tags);
    super.status = record.status;
    super.priority = record.priority;
    super.flag = record.flag;
    super.start = record.start;
    super.due = record.due;
    super.estimate = record.estimate;
    super.reminders = List.of(record.reminders);
    super.repeat = record.repeat?.copy();
    super.nextRepeat = record.nextRepeat;
    super.repeatCount = record.repeatCount;
    super.remind = record.remind?.copy();
    super.nextRemind = record.nextRemind;
    super.remindCount = record.remindCount;
    super.completedDate = record.completedDate;
    super.completedBy = record.completedBy;
    super.dependencies = List.of(record.dependencies);
    super.blockedBy = List.of(record.blockedBy);
    super.blockedUntil = List.of(record.blockedUntil);
    super.comprisedOf = List.of(record.comprisedOf);
    super.assignees = List.of(record.assignees);
    super.memberships = List.of(record.memberships);
    super.links = record.links.copy();
    super.notes = record.notes;
    super.author = record.author;
    super.editedBy = record.editedBy;
    super.people = record.people?.copy();
    super.mail = record.mail?.copy();
    super.issue = record.issue?.copy();
    super.workflow = record.workflow?.copy();
  }

  // ── the mutation API's hand (D2 §2.3) ───────────────────────────────────

  /// Claims this section for [document], or releases it when null.
  ///
  /// Throws when the section is already owned by a *different* document: two
  /// owners would mean two change streams for one section, which is the seam
  /// this whole file exists to close.
  @internal
  void applyOwner(WebworkDocument? document) {
    if (document != null &&
        _document != null &&
        !identical(_document, document)) {
      throw StateError(
        'Section $id is already owned by another document. Clone it before '
        'adding it to a second one.',
      );
    }
    _document = document;
  }

  @internal
  set applyHeadline(String value) => super.headline = value;

  @internal
  set applyType(WebworkBodyKind value) => _type = value;

  @internal
  set applyCategories(List<String> value) => super.categories = List.of(value);

  @internal
  set applyContent(Map<String, Object?> value) =>
      _content = webworkFreezeMap(value);

  @internal
  set applyChildren(List<WebworkChild> value) =>
      _children = List.unmodifiable(value);

  @internal
  set applyUpdated(DateTime value) => super.updated = value.toUtc();

  @internal
  set applyPresentation(WebworkPresentation? value) => super.presentation =
      value == null || value.isEmpty ? null : value.toMap();

  @internal
  set applyTemplate(bool value) => super.template = value;

  @internal
  set applySource(String? value) =>
      super.source = webworkCheckSectionSource(value);

  /// Replaces the item fields [_adoptRecord] takes (the record's planning,
  /// dependency, link, people and extension fields …) with [record]'s.
  @internal
  set applyRecord(TomItem record) => _adoptRecord(record);
}

/// The in-memory body of a text type (format spec §3.6: `text/markdown` and
/// the other `text/*` types Webwork knows): the text under one key, so that
/// every path that carries a section's [WebworkSection.content] — the §7
/// inverses, a merge, a clone — carries it unchanged.
abstract final class WebworkTextBody {
  /// The key the text is held under.
  static const String key = 'text';

  /// The body holding [text].
  static Map<String, Object?> of(String text) => {key: text};
}

/// The §3.1 field-11 grammar: a scheme (a letter, then letters, digits, `+`,
/// `-` or `.`), a colon, and at least one character of anything.
///
/// Deliberately the whole check (arc S18): the namespace is open, so the part
/// after the colon belongs to whichever connector wrote it, and a scheme this
/// build has never heard of is as valid as `mail:`.
final RegExp webworkSectionSourcePattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9+.\-]*:[\s\S]+$',
);

/// Whether [value] is a well-formed §3.1 field-11 anchor.
bool webworkIsSectionSource(String value) =>
    webworkSectionSourcePattern.hasMatch(value);

/// [value], or an [ArgumentError] when it is not a field-11 anchor. Null
/// passes: the field is optional.
String? webworkCheckSectionSource(String? value) {
  if (value == null || webworkIsSectionSource(value)) return value;
  throw ArgumentError.value(
    value,
    'source',
    'is not an external anchor: expected "<scheme>:<rest>"',
  );
}

/// Deep-freezes a section body: an unmodifiable copy at every level.
///
/// Shallow `Map.unmodifiable` would leave a nested list or map writable, and a
/// spreadsheet's cells or a document's block tree live exactly there — so a
/// shallow freeze would close the seam only for the section types that happen
/// to be flat. The walk costs one pass over a body the codec has just built
/// anyway, which is the same order, not a new one.
Map<String, Object?> webworkFreezeMap(Map<String, Object?> map) =>
    Map.unmodifiable({
      for (final entry in map.entries) entry.key: _freezeValue(entry.value),
    });

/// Deep-freezes a list of strings (categories) — no nesting to walk.
List<String> webworkFreezeList(List<String> list) => List.unmodifiable(list);

Object? _freezeValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        entry.key.toString(): _freezeValue(entry.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeValue));
  }
  return value;
}
