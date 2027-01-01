import 'dart:async';

import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../ical/icalendar.dart';
import '../query/index_sections.dart';
import 'board.dart';
import 'change_event.dart';
import 'document.dart';
import 'item_stores.dart';
import 'mutation.dart';
import 'section.dart';
import 'section_index_target.dart';
import 'user_message.dart';

/// The property a todo's tags answer under in the D2 §6a index and the board
/// lookup — what the D19 `tag` facet lowers onto.
const webworkTodoTagsProperty = 'tags';

/// The inverse of one write through [WebworkItemIndex] (D8 §3.3).
///
/// Each store has its own inverse, and there is no honest way to collapse them
/// into one. A document item's inverse is its **section's children** — the
/// existing [WebworkChildrenEdit], the encoding the checklist editor emits
/// too, a section's items being its inline children (format 2.0); a
/// collaboration todo's is the previous annotation, restored through the
/// store; any other store's is the previous item written back. So this is a
/// union *over* the existing encodings rather than a replacement for them, and
/// [contentEdit] hands the section variant's mutation straight back, for the
/// one caller that needs to know whether a write reached a *section* — the
/// document's recorder already holds it either way.
sealed class WebworkTodoEdit {
  /// A short, user-facing label — one per undo group.
  final ForgeText label;

  /// The todo that was written.
  final String todoId;

  /// The section the todo lives in (document) or is anchored on (sidecar);
  /// for another store, the item's home container (or the store).
  final String sectionId;

  const WebworkTodoEdit({
    required this.label,
    required this.todoId,
    required this.sectionId,
  });

  WebworkIndexSource get source;

  /// The section's inverse, or null when the write touched no section.
  WebworkMutation? get contentEdit => null;

  /// Restores the todo to its pre-write value **in its own origin store**.
  ///
  /// Deliberately not "restore the index": the index is derived, so undoing a
  /// write means undoing it where the write landed and rebuilding from there.
  Future<void> undo();

  @override
  String toString() => 'WebworkTodoEdit($label on ${source.name} $todoId)';
}

/// The inverse of a write to a section's items.
final class WebworkSectionTodoEdit extends WebworkTodoEdit {
  /// The section that was written — held because the inverse restores
  /// *into* a section and the index's own entries are snapshots.
  final WebworkSection section;

  @override
  final WebworkMutation contentEdit;

  WebworkSectionTodoEdit({
    required this.section,
    required this.contentEdit,
    required super.todoId,
  }) : super(label: contentEdit.label, sectionId: section.id);

  @override
  WebworkIndexSource get source => WebworkIndexSource.section;

  @override
  Future<void> undo() async => webworkUndoMutation(section, contentEdit);
}

/// The inverse of a write to a collaboration bucket.
///
/// A thin wrapper around the **D11 §3.5 reversal** rather than a second
/// implementation of one. It used to hold the previous annotation and call
/// `store.updateTodo` itself, which made this file an authoring path of its own
/// — the one exemption seam S8-A carried that was genuinely authoring — and
/// made the reversal one-directional: it restored, and produced nothing to
/// restore *from*, so a write reached through the index could be undone but
/// never redone.
final class WebworkCollaborationTodoEdit extends WebworkTodoEdit {
  TomAnnotationEdit _edit;

  WebworkCollaborationTodoEdit({
    required TomAnnotationEdit edit,
    required super.sectionId,
    required super.label,
  }) : _edit = edit,
       super(todoId: edit.annotationId);

  /// The reversal to hand to `WebworkUndoStack.recordAnnotation`.
  ///
  /// Carries the item with its provenance, because its `updated` moves on
  /// every write and D11 §7.2 merges on that stamp: restoring the payload while leaving a newer
  /// `updated` behind would make an undone edit win a later merge against the
  /// value it was undone back to.
  ///
  /// A caller records this **or** calls [undo]; never both. Each flips its own
  /// copy of the direction, so driving the same write from two places leaves
  /// them disagreeing about which way is back.
  TomAnnotationEdit get annotationEdit => _edit;

  @override
  WebworkIndexSource get source => WebworkIndexSource.collaboration;

  /// Applies the reversal and keeps what it produced, so calling this twice is
  /// undo-then-redo — the same one-code-path shape `WebworkUndoStack` uses, so
  /// a redo cannot drift from the undo it mirrors.
  @override
  Future<void> undo() async => _edit = await _edit.undo();
}

/// The inverse of a write to another store — a todo file, the mail store:
/// the previous item, written back.
final class WebworkStoreTodoEdit extends WebworkTodoEdit {
  /// The store that was written.
  final TomItemStore store;

  @override
  final WebworkIndexSource source;

  TomItem _restore;

  WebworkStoreTodoEdit({
    required this.store,
    required this.source,
    required TomItem previous,
    required super.label,
    required super.sectionId,
  }) : _restore = previous,
       super(todoId: previous.id);

  /// Writes the item back as it was before; a second call re-applies the
  /// write, so undo and redo are one call, as they are for an annotation.
  @override
  Future<void> undo() async {
    final current = (await store.read(todoId))?.item;
    await store.write(_restore);
    if (current != null) _restore = current;
  }
}

/// A store the item index reads besides the document and its folder's
/// sidecar, with the origin its entries carry.
class WebworkIndexedStore {
  const WebworkIndexedStore(this.store, this.origin);

  final TomItemStore store;
  final WebworkIndexSource origin;
}

/// The item index (D2 §6a): the todos of the open document, of its folder's
/// collaboration file and of any further store (todo files, the mail store),
/// one [TomIndexEntry] each, under `tom_query`'s [TomIndex] contract — the
/// model behind the Boards panel, the boards' item cards, smart lists and the
/// D8 §3.3 write-through.
///
/// **Its own instance, not `tom_todo_model`'s `TomItemIndex`.** That index
/// keeps a projection of each item; a board card, a todo row and the
/// write-through need the whole item, and the document's half is read
/// synchronously, as a shell rebuilds in the turn an edit lands.
///
/// What it holds, in this order:
///
/// * **The document's items** — each section's inline items: every item of a
///   `list` section, and an item elsewhere when it is typed `todo` (a todo view
///   is the index filtered by the `todo` type). An entry's owner is the
///   section, its origin [WebworkIndexSource.section]. A section item itself
///   is no entry.
/// * **The folder's collaboration todos**, read through
///   [WebworkSidecarItemStore]; owner the section they are anchored on, origin
///   [WebworkIndexSource.collaboration].
/// * **Every further store** ([WebworkIndexedStore]), read by [load]; owner
///   the item's home container, else the store, origin as given.
///
/// [valueOf] answers the item's fields by their board keys, `type` as the
/// item types computed in their context (a home's kind, the kinds of the
/// containers its memberships name, D2 §2.1), and `category` from the owning
/// section ([WebworkIndexSections]).
///
/// ## Writing through (D8 §3.3)
///
/// [apply] (and [setStatus]) write a todo **to the store it came from** and
/// return the matching [WebworkTodoEdit]: a document item through its
/// section's children (the D2 §2.3 API, so the inverse, the dirty flag and the
/// §8.2 event are the document's), a collaboration todo through the sidecar
/// store's D11 §3.5 edit, any other item through its store. A write that
/// changes nothing returns null.
///
/// ## Staying current
///
/// The index is **derived**: a write touches nothing here. The document half
/// converges from the D2 §8.2 stream ([applyEvent], which re-reads the section
/// an event names), the collaboration half from the store's change stream
/// ([refreshAnnotations]), the further stores from their `watch` (followed by
/// [load], which re-reads the item named and fires [changes]).
class WebworkItemIndex with TomIndexQuery<TomItem> {
  final List<WebworkSection> _sections;

  /// The document's todos, by section id.
  final Map<String, List<TomItem>> _items;

  /// The collaboration todos, by the section they are anchored on.
  final Map<String, List<TomItem>> _anchored;

  final WebworkSidecarItemStore? _sidecar;
  final List<WebworkIndexedStore> _stores;

  /// The further stores' items, by store, in each store's order.
  final Map<WebworkIndexedStore, List<TomStoredItem>> _stored = Map.identity();

  final _subscriptions = <StreamSubscription<TomItemChange>>[];
  final _changes = StreamController<void>.broadcast(sync: true);

  WebworkItemIndex._(
    this._sections,
    this._items,
    this._anchored,
    this._sidecar,
    this._stores,
  );

  late final WebworkIndexSections _sectionFacts = WebworkIndexSections(
    () => _sections,
  );

  /// Builds the index over a document's [sections], its folder's
  /// [annotations] store (when there is one) and further [stores], whose
  /// items arrive with [load]. [author] and [clock] stamp a
  /// collaboration write (D11 §1.3).
  factory WebworkItemIndex.build({
    List<WebworkSection> sections = const [],
    TomAnnotationStore? annotations,
    List<WebworkIndexedStore> stores = const [],
    String? author,
    DateTime Function()? clock,
  }) {
    final sidecar = annotations == null
        ? null
        : WebworkSidecarItemStore(annotations, author: author, clock: clock);
    return WebworkItemIndex._(
      [...sections],
      {
        for (final section in sections)
          section.id: webworkSectionTodos(section),
      },
      sidecar == null ? {} : _anchoredOf(sidecar),
      sidecar,
      List.unmodifiable(stores),
    );
  }

  /// [WebworkItemIndex.build], with the further [stores] read and followed:
  /// an added or changed item is read again, a removed one dropped, and
  /// [changes] fires, until [dispose].
  static Future<WebworkItemIndex> load({
    List<WebworkSection> sections = const [],
    TomAnnotationStore? annotations,
    List<WebworkIndexedStore> stores = const [],
    String? author,
    DateTime Function()? clock,
  }) async {
    final index = WebworkItemIndex.build(
      sections: sections,
      annotations: annotations,
      stores: stores,
      author: author,
      clock: clock,
    );
    await index._reloadStores();
    index._followStores();
    return index;
  }

  static Map<String, List<TomItem>> _anchoredOf(
    WebworkSidecarItemStore sidecar,
  ) {
    final out = <String, List<TomItem>>{};
    for (final (anchor, item) in sidecar.todosByAnchor()) {
      out.putIfAbsent(anchor, () => []).add(item);
    }
    return out;
  }

  /// The same index over the same sources, read again from scratch.
  WebworkItemIndex rebuild() {
    final index = WebworkItemIndex._(
      _sections,
      {for (final s in _sections) s.id: webworkSectionTodos(s)},
      _sidecar == null ? {} : _anchoredOf(_sidecar),
      _sidecar,
      _stores,
    );
    index._stored.addAll(_stored);
    return index;
  }

  @override
  Set<String> get properties => const {
    ...WebworkIndexSections.properties,
    'id',
    'title',
    'description',
    WebworkMatchKey.status,
    WebworkMatchKey.priority,
    WebworkMatchKey.due,
    'estimate',
    'tags',
    'dependencies',
    'blocked_by',
    'blocked_until',
    'notes',
    'author',
    'completed_by',
    'created',
    'updated',
    'completed_date',
  };

  @override
  Object? valueOf(TomIndexEntry<TomItem> entry, String key) {
    if (!_sectionFacts.answersFor(entry.ownerId)) return null;
    if (key == WebworkMatchKey.type) {
      return [for (final t in entry.payload.types(_contextOf(entry))) t.wire];
    }
    return boardItemProperty(entry.payload, key) ??
        _sectionFacts.valueOf(entry.ownerId, key);
  }

  /// What [TomItem.types] needs beyond the record: the kind of the section an
  /// entry is at home in, and of the sections its memberships name.
  TomItemTypeContext _contextOf(TomIndexEntry<TomItem> entry) =>
      TomItemTypeContext(
        home: _kindOf(entry.ownerId),
        kindOf: (ref) => _kindOf(ref.startsWith('#') ? ref.substring(1) : ref),
      );

  TomContainerKind? _kindOf(String sectionId) {
    final section = _sections.where((s) => s.id == sectionId).firstOrNull;
    return section == null ? null : webworkContainerKind(section.type);
  }

  @override
  List<TomIndexEntry<TomItem>> get entries {
    final out = <TomIndexEntry<TomItem>>[];
    for (final section in _sections) {
      for (final item in _items[section.id] ?? const <TomItem>[]) {
        out.add(
          TomIndexEntry<TomItem>(
            payload: item,
            id: item.id,
            ownerId: section.id,
            origin: WebworkIndexSource.section,
          ),
        );
      }
    }
    for (final bucket in _anchored.entries) {
      for (final todo in bucket.value) {
        out.add(
          TomIndexEntry<TomItem>(
            payload: todo,
            id: todo.id,
            ownerId: bucket.key,
            origin: WebworkIndexSource.collaboration,
          ),
        );
      }
    }
    for (final indexed in _stores) {
      for (final stored in _stored[indexed] ?? const <TomStoredItem>[]) {
        out.add(
          TomIndexEntry<TomItem>(
            payload: stored.item,
            id: stored.item.id,
            ownerId: stored.home.container ?? stored.home.store,
            origin: indexed.origin,
          ),
        );
      }
    }
    return out;
  }

  /// The tasks a calendar export writes (D9 §6.2), owner by owner.
  List<WebworkICalTodo> toICalTodos() => [
    for (final e in entries)
      WebworkICalTodo(todo: e.payload, sectionId: e.ownerId),
  ];

  // ── staying current ─────────────────────────────────────────────────────

  /// Folds one D2 §8.2 event in by re-reading the section it names; true when
  /// the index moved.
  bool applyEvent(WebworkChangeEvent event, WebworkDocument document) {
    final target =
        webworkSectionIndexTarget(event, document) ??
        _todoChildrenTarget(event, document);
    if (target == null) return false;
    final id = target.id;
    final section = target.section;
    _sectionFacts.invalidate();
    if (section == null) {
      // `_sections` is what [entries] walks, so it alone decides whether this
      // changed anything; dropping the items is housekeeping that keeps a long
      // session from retaining the bodies of sections it has deleted.
      _items.remove(id);
      final before = _sections.length;
      _sections.removeWhere((s) => s.id == id);
      return _sections.length != before;
    }
    if (!_sections.any((s) => s.id == id)) {
      // Appended, which is where `document.sections` puts a new section too —
      // it is insertion-ordered, so this keeps the two agreeing about order.
      _sections.add(section);
    }
    _items[id] = webworkSectionTodos(section);
    return true;
  }

  /// A children or inline-item change on a section that is not a list: the
  /// shared filter skips it, a list's children being its only items there —
  /// but a todo typed `todo` sits in any section, so the change matters when
  /// the section holds one now or held one before.
  WebworkSectionIndexTarget? _todoChildrenTarget(
    WebworkChangeEvent event,
    WebworkDocument document,
  ) {
    final id = event.sectionId;
    if (!webworkChangesInlineItems(event.kind) || id == null) {
      return null;
    }
    final section = document.sections[id];
    final holds = section != null && webworkSectionTodos(section).isNotEmpty;
    final held = _items[id]?.isNotEmpty ?? false;
    return holds || held ? (id: id, section: section) : null;
  }

  /// Reads the collaboration todos again; false when there is no store.
  bool refreshAnnotations() {
    final sidecar = _sidecar;
    if (sidecar == null) return false;
    _anchored
      ..clear()
      ..addAll(_anchoredOf(sidecar));
    return true;
  }

  /// The folder's collaboration store, or null.
  TomAnnotationStore? get annotationStore => _sidecar?.annotations;

  Future<void> _reloadStores() async {
    for (final indexed in _stores) {
      final items = <TomStoredItem>[];
      await for (final item in indexed.store.readAll()) {
        final stored = await indexed.store.read(item.id);
        if (stored != null && _isTodo(stored, indexed)) items.add(stored);
      }
      _stored[indexed] = items;
    }
    _changes.add(null);
  }

  /// Whether a further store's item is an entry: a todo — or anything the
  /// device index holds, which kept only what this index would show of its
  /// document (a list's items among them).
  bool _isTodo(TomStoredItem stored, WebworkIndexedStore indexed) =>
      indexed.origin == WebworkIndexSource.deviceIndex ||
      stored.item.hasStoredType(TomItemType.todo);

  void _followStores() {
    for (final indexed in _stores) {
      _subscriptions.add(
        indexed.store.watch().listen((change) => _applyStore(indexed, change)),
      );
    }
  }

  Future<void> _applyStore(
    WebworkIndexedStore indexed,
    TomItemChange change,
  ) async {
    final stored = change.kind == TomItemChangeKind.removed
        ? null
        : await indexed.store.read(change.id);
    // The read may finish after [dispose]: a disposed index takes nothing.
    if (_changes.isClosed) return;
    // Looked up after the read: another change may have moved the list.
    final items = _stored[indexed] ??= [];
    final at = items.indexWhere((s) => s.item.id == change.id);
    if (stored == null || !_isTodo(stored, indexed)) {
      if (at < 0) return;
      items.removeAt(at);
    } else if (at < 0) {
      items.add(stored);
    } else {
      items[at] = stored;
    }
    _changes.add(null);
  }

  /// Fires after a further store moved the index.
  Stream<void> get changes => _changes.stream;

  /// Stops following the further stores and closes [changes].
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    await _changes.close();
  }

  /// The entries in the done group.
  Iterable<TomIndexEntry<TomItem>> get done =>
      entries.where((e) => e.payload.isDone);

  /// The open entries, todo groups excluded.
  Iterable<TomIndexEntry<TomItem>> get open =>
      entries.where((e) => !e.payload.isDone && !e.payload.isGroup);

  /// The entry of the todo [id], or null.
  TomIndexEntry<TomItem>? byId(String id) {
    for (final entry in entries) {
      if (entry.payload.id == id) return entry;
    }
    return null;
  }

  // ── D8 §3.3 write-through ──────────────────────────────────────────────────

  /// Applies [mutate] to the todo [todoId] in the store it came from.
  Future<WebworkTodoEdit?> apply(
    String todoId,
    void Function(TomItem draft) mutate, {
    required ForgeText label,
  }) {
    final entry = _requireEntry(todoId);
    final origin = entry.origin as WebworkIndexSource;
    return switch (origin) {
      WebworkIndexSource.section => _writeSection(entry, mutate, label),
      WebworkIndexSource.collaboration => _writeCollaboration(
        entry,
        mutate,
        label,
      ),
      WebworkIndexSource.todoFile ||
      WebworkIndexSource.mail => _writeStore(entry, mutate, label),
      // Read-only: the item is edited in its document, which opening it
      // loads (D4 §2.1).
      WebworkIndexSource.deviceIndex => throw StateError(
        'Todo "$todoId" comes from the device index, which is read-only: '
        'open its document to change it',
      ),
    };
  }

  /// Moves the todo [todoId] to [status], keeping the completion facts true.
  Future<WebworkTodoEdit?> setStatus(
    String todoId,
    TomTodoStatus status, {
    required DateTime on,
    String? by,
  }) => apply(
    todoId,
    (draft) => draft.changeStatus(status, on: on, by: by),
    label: const WebworkCoreText('undo.setStatusText.label'),
  );

  TomIndexEntry<TomItem> _requireEntry(String todoId) {
    final entry = byId(todoId);
    if (entry == null) {
      throw StateError('No todo "$todoId" in this index');
    }
    return entry;
  }

  Future<WebworkTodoEdit?> _writeSection(
    TomIndexEntry<TomItem> entry,
    void Function(TomItem draft) mutate,
    ForgeText label,
  ) async {
    final section = _sections.where((s) => s.id == entry.ownerId).firstOrNull;
    if (section == null) {
      throw StateError(
        'Section "${entry.ownerId}" is no longer among the indexed '
        'sections, so todo "${entry.payload.id}" cannot be written',
      );
    }
    final at = section.children.indexWhere(
      (c) => c.isInline && c.item!.id == entry.payload.id,
    );
    if (at < 0) {
      throw StateError(
        'Todo "${entry.payload.id}" is no longer in section "${section.id}"',
      );
    }
    final draft = section.children[at].item!.copy();
    mutate(draft);
    // The inverse comes back **from the write**, never captured here
    // beforehand: `webworkWriteChildren` routes to the owning document's
    // D2 §2.3 `setChildren`, so the inverse, the `updated` bump, the dirty
    // flag, the D2 §8.2 event and the recorder entry are all the API's,
    // computed once. It answers "nothing changed" with null, and so does this.
    final undo = webworkWriteChildren(section, [
      for (var i = 0; i < section.children.length; i++)
        i == at ? WebworkChild.inline(draft) : section.children[i],
    ], label: label);
    if (undo == null) return null;
    return WebworkSectionTodoEdit(
      section: section,
      contentEdit: undo,
      todoId: entry.payload.id,
    );
  }

  Future<WebworkTodoEdit?> _writeCollaboration(
    TomIndexEntry<TomItem> entry,
    void Function(TomItem draft) mutate,
    ForgeText label,
  ) async {
    final sidecar = _sidecar;
    if (sidecar == null) {
      throw StateError(
        'This index was built without an annotation store, so '
        'collaboration todo "${entry.payload.id}" cannot be written',
      );
    }
    await sidecar.annotations.loadAnchor(entry.ownerId);
    final current = sidecar.todoAt(entry.ownerId, entry.payload.id);
    if (current == null) {
      throw StateError(
        'Todo "${entry.payload.id}" is no longer anchored on '
        'section "${entry.ownerId}"',
      );
    }
    final draft = current.copy();
    mutate(draft);
    // The store's D11 §3.5 edit, which carries the no-op guard: the item's
    // `updated` stamp is what §7.2 reconciles on, so writing an unchanged todo
    // would move this device ahead of a remote edit it never saw.
    final edit = await sidecar.edit(draft, label: label);
    if (edit == null) return null;
    return WebworkCollaborationTodoEdit(
      edit: edit,
      sectionId: entry.ownerId,
      label: label,
    );
  }

  Future<WebworkTodoEdit?> _writeStore(
    TomIndexEntry<TomItem> entry,
    void Function(TomItem draft) mutate,
    ForgeText label,
  ) async {
    final indexed = _stores.firstWhere(
      (s) => (_stored[s] ?? const []).any((i) => i.item.id == entry.id),
    );
    final current = (await indexed.store.read(entry.id))?.item;
    if (current == null) {
      throw StateError(
        'Todo "${entry.id}" is no longer in store "${indexed.store.storeId}"',
      );
    }
    final draft = current.copy();
    mutate(draft);
    if (draft == current) return null;
    await indexed.store.write(draft);
    return WebworkStoreTodoEdit(
      store: indexed.store,
      source: indexed.origin,
      previous: current,
      label: label,
      sectionId: entry.ownerId,
    );
  }
}

/// [section]'s todos in the item index: every inline item of a `list`
/// section, and an inline item elsewhere when it is typed `todo`.
List<TomItem> webworkSectionTodos(WebworkSection section) => [
  for (final child in section.children)
    if (child.isInline &&
        (section.type == WebworkBodyKind.list ||
            child.item!.hasStoredType(TomItemType.todo)))
      child.item!,
];

/// The kind of container a section of [kind] is, for the computed item types
/// (D2 §2.1).
TomContainerKind webworkContainerKind(WebworkBodyKind kind) => switch (kind) {
  WebworkBodyKind.list => TomContainerKind.list,
  WebworkBodyKind.journal => TomContainerKind.journal,
  WebworkBodyKind.mindmap => TomContainerKind.mindmap,
  WebworkBodyKind.smartlist => TomContainerKind.smartlist,
  _ => TomContainerKind.other,
};
