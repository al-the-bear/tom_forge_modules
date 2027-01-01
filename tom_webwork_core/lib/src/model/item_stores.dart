/// The document and the folder sidecar as item stores (D2 §2.4).
///
/// Only Webwork knows its format, so its two stores live here, beside the
/// generic ones of `tom_todo_model`: an open document — bundle, ZIP or KDBX,
/// whichever container it was read from — and the folder's collaboration
/// store, whose todos are items anchored on a section. They are in core
/// because the shell builds them and the item index reads them.
library;

import 'dart:async';
import 'dart:convert';

import 'package:tom_annotations/tom_annotations.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'change_event.dart';
import 'document.dart';
import 'item_operations.dart';
import 'user_message.dart';

/// An open [document] as an item store: its sections and their light items.
///
/// Every field is held. An item's home container is where it sits: a light
/// item's holder, a section's parent slot. A write goes through the D2 §2.3
/// mutation API ([WebworkItemOperations.writeItem], `deleteItem`), so it is
/// one undoable step on the document's history and an edit like any other;
/// it reaches the container only on the user's Save, as every edit does.
///
/// [watch] reports an item added, changed or removed, read from the
/// document's D2 §8.2 stream: the sections an event names are read again and
/// their items compared with what was last seen, so a change made by any
/// surface — an editor, a script, a merge — is reported once.
class WebworkDocumentItemStore implements TomItemStore {
  WebworkDocumentItemStore(
    this.document, {
    required this.storeId,
    this.readOnly = false,
  }) {
    _seen = _snapshot();
  }

  /// The open document.
  final WebworkDocument document;

  /// The document's locator.
  @override
  final String storeId;

  @override
  final bool readOnly;

  @override
  TomFieldSet get heldFields => TomFieldSet.all;

  late Map<String, String> _seen;
  StreamSubscription<WebworkChangeEvent>? _subscription;
  late final StreamController<TomItemChange> _changes =
      StreamController<TomItemChange>.broadcast(
        onListen: _follow,
        onCancel: _unfollow,
      );

  TomStoredItem _stored(String id) => TomStoredItem(
    document.item(id)!.copy(),
    TomItemHome(store: storeId, container: document.containerOf(id)),
  );

  @override
  Future<TomStoredItem?> read(String id) async =>
      document.item(id) == null ? null : _stored(id);

  @override
  Stream<TomItem> readAll() async* {
    for (final id in document.itemIds.toList()) {
      final item = document.item(id);
      if (item != null) yield item.copy();
    }
  }

  /// Writes [item] whole: an item the document holds is replaced in place,
  /// a new one is put into [container] (the root when null).
  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    document.writeItem(item, holderId: container);
    return _stored(item.id);
  }

  @override
  Future<bool> delete(String id) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    if (document.item(id) == null) return false;
    document.deleteItem(id);
    return true;
  }

  @override
  Stream<TomItemChange> watch() => _changes.stream;

  void _follow() {
    _seen = _snapshot();
    _subscription = document.changes.listen((_) => _report());
  }

  void _unfollow() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  /// Compares the items with what was last seen and reports the difference.
  void _report() {
    final now = _snapshot();
    for (final MapEntry(:key, :value) in now.entries) {
      final before = _seen[key];
      if (before == null) {
        _changes.add(
          TomItemChange(TomItemChangeKind.added, key, store: storeId),
        );
      } else if (before != value) {
        _changes.add(
          TomItemChange(TomItemChangeKind.changed, key, store: storeId),
        );
      }
    }
    for (final id in _seen.keys) {
      if (!now.containsKey(id)) {
        _changes.add(
          TomItemChange(TomItemChangeKind.removed, id, store: storeId),
        );
      }
    }
    _seen = now;
  }

  /// Every item's record, as text to compare, by id.
  Map<String, String> _snapshot() => {
    for (final id in document.itemIds)
      id: jsonEncode([document.item(id)!.toMap(), document.containerOf(id)]),
  };

  /// Stops reporting.
  Future<void> dispose() => _changes.close();
}

/// A folder's collaboration todos (D11 §1.3) as an item store: each todo of
/// [annotations] is an item at home in the section its bucket is keyed by.
///
/// It holds the base fields. A collaboration todo is the item itself (D11
/// §1.3), its provenance its own: a new todo is created by [author] now
/// unless the item says otherwise, and an edit stamps the item's `updated`
/// and `edited_by` with now and [author], keeping who raised it. Every write is a
/// `TomTodoAnnotationEdit` (D11 §3.5), handed to [onEdit] so the host
/// records it on the document's history: an edit made here is undone with
/// the user's other edits. The backend — a sidecar file or GitHub Issues
/// (`tom_annotations`) — is the store's own business.
class WebworkSidecarItemStore implements TomItemStore {
  WebworkSidecarItemStore(
    this.annotations, {
    this.author,
    DateTime Function()? clock,
    this.onEdit,
    this.readOnly = false,
  }) : _clock = clock ?? DateTime.now;

  /// The folder's collaboration store.
  final TomAnnotationStore annotations;

  /// Who writes through this store: the editor an edit records, the author
  /// of a todo created here. Null records an edit as unattributed; creating a
  /// todo then needs the item's own `author`.
  final String? author;

  /// Receives every edit made here, for the host's history.
  final void Function(TomAnnotationEdit edit)? onEdit;

  final DateTime Function() _clock;

  @override
  final bool readOnly;

  /// The folder of the collaboration file.
  @override
  String get storeId => annotations.scope.folder;

  @override
  TomFieldSet get heldFields => TomFieldSet.base;

  (String, TomAnnotatedTodo)? _find(String id) {
    for (final MapEntry(key: anchor, value: bucket)
        in annotations.allAnchors()) {
      for (final todo in bucket.todos) {
        if (todo.id == id) return (anchor, todo);
      }
    }
    return null;
  }

  /// Every todo with the section it is anchored on, in the store's order —
  /// read synchronously, as the item index reads it.
  Iterable<(String, TomItem)> todosByAnchor() sync* {
    for (final MapEntry(key: anchor, value: bucket)
        in annotations.allAnchors()) {
      for (final todo in bucket.todos) {
        yield (anchor, todo.item);
      }
    }
  }

  /// The todo [id] anchored on [anchor], or null.
  TomItem? todoAt(String anchor, String id) => annotations
      .annotationsFor(anchor)
      .todos
      .where((t) => t.id == id)
      .firstOrNull
      ?.item;

  /// Edits the todo [item] names where it is anchored, stamped with now and
  /// [author], keeping who raised it; returns the D11 §3.5 edit, or null when
  /// nothing changed. A todo the store does not hold is a [StateError].
  Future<TomTodoAnnotationEdit?> edit(
    TomItem item, {
    ForgeText label = const WebworkCoreText('undo.editTodoText.label'),
  }) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    final found = _find(item.id);
    if (found == null) {
      throw StateError('No collaboration todo "${item.id}" in $storeId');
    }
    final (anchor, current) = found;
    final edit = await TomTodoAnnotationEdit.update(
      annotations,
      anchor,
      current.withItem(item),
      label: label,
      editedAt: _clock(),
      editor: author,
    );
    if (edit != null) onEdit?.call(edit);
    return edit;
  }

  TomStoredItem _stored(String anchor, TomAnnotatedTodo annotated) =>
      TomStoredItem(
        annotated.item.copy(),
        TomItemHome(store: storeId, container: anchor),
      );

  @override
  Future<TomStoredItem?> read(String id) async {
    final found = _find(id);
    return found == null ? null : _stored(found.$1, found.$2);
  }

  @override
  Stream<TomItem> readAll() async* {
    for (final MapEntry(value: bucket) in annotations.allAnchors().toList()) {
      for (final todo in bucket.todos) {
        yield todo.item.copy();
      }
    }
  }

  /// Writes [item] into the bucket of the section [container]; an existing
  /// todo is edited where it is. A new todo needs its [container].
  @override
  Future<TomStoredItem> write(TomItem item, {String? container}) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    final lacking = heldFields.lacking(item);
    if (lacking.isNotEmpty) {
      throw TomFieldsNotHeldException(storeId, item.id, lacking);
    }
    final now = _clock();
    final found = _find(item.id);
    if (found == null) {
      if (container == null) {
        throw ArgumentError.value(
          item.id,
          'item',
          'A new collaboration todo needs the section it is anchored on',
        );
      }
      final creator = item.author ?? author;
      if (creator == null) {
        throw ArgumentError.value(
          item.id,
          'item',
          'A new collaboration todo needs an author: the item names none and '
              'the store writes for nobody',
        );
      }
      final added = TomAnnotatedTodo(
        item: item.copy()
          ..created = item.created ?? now
          ..author = creator,
      );
      final edit = await TomTodoAnnotationEdit.add(
        annotations,
        container,
        added,
        label: const WebworkCoreText('undo.addTodoText.label'),
      );
      onEdit?.call(edit);
      return _stored(container, added);
    }
    await edit(item);
    return (await read(item.id))!;
  }

  @override
  Future<bool> delete(String id) async {
    if (readOnly) throw TomStoreReadOnlyException(storeId);
    final found = _find(id);
    if (found == null) return false;
    final edit = await TomTodoAnnotationEdit.remove(
      annotations,
      found.$1,
      id,
      label: const WebworkCoreText('undo.deleteTodoText.label'),
    );
    if (edit != null) onEdit?.call(edit);
    return true;
  }

  /// The store's changes to todos, by id.
  @override
  Stream<TomItemChange> watch() => annotations.changes
      .where((change) => change.kind == TomAnnotationKind.todo)
      .map(
        (change) => TomItemChange(
          switch (change.change) {
            TomAnnotationChangeKind.added => TomItemChangeKind.added,
            TomAnnotationChangeKind.updated => TomItemChangeKind.changed,
            TomAnnotationChangeKind.removed => TomItemChangeKind.removed,
          },
          change.id,
          store: storeId,
        ),
      );
}
