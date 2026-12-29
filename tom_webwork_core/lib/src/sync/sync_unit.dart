/// The two Webwork sync units: a document (D1) and a folder's collaboration
/// sidecar (D11).
///
/// The D28 §9 loop is `tom_core_sync`'s [TomSyncEngine], which converges a
/// [TomSyncUnit] and never knows which kind it has — so a sidecar converges
/// through **the same loop** as a document, with its own head, state and
/// cadence. What is Webwork's is here: how each unit reads, merges (D1 §8.3
/// per section, D11 §7.2 per annotation item) and commits its container.
library;

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:tom_core_sync/tom_core_sync.dart';
import 'dart:async';

import 'package:tom_core_storage/tom_core_storage.dart';

import '../model/section.dart';
import '../storage/document_store.dart';
import '../store/merge.dart';

/// A document (D1) as a sync unit.
///
/// **Only what the user saved is pushed** (D28 §3 as amended, D4 §4.3): an
/// edit makes the document unsaved, kept on the device, and the loop leaves
/// it alone; an explicit save ([requestSave], or the store's own save, which
/// is one cycle in itself) makes its current state the one to push. While
/// the document has unsaved changes the background cycle only pulls and
/// merges remote work into it, which stays unsaved.
///
/// A thin adapter, and thin on purpose: [WebworkDocumentStore.save] already
/// owns the CAS retry, the re-merge between attempts and the `.history/`
/// snapshotting, so this class adds exactly one thing the store cannot know —
/// the losers a *pull* produced, which only the following push can snapshot.
final class WebworkDocumentSyncUnit implements TomSyncUnit {
  final WebworkDocumentStore store;

  /// The open document. A pull merges into [WebworkOpenDocument.document] in
  /// place (D2 §7), so the object the shell holds is the object the loop
  /// converges, for the life of the handle.
  final WebworkOpenDocument open;

  /// Losers from a merge the *pull* phase performed. They have to reach
  /// `.history/` (D28 §5), and the only write that can put them there is the
  /// push that follows, so they are held between the two phases.
  final Map<String, WebworkSection> _pendingHistory = {};

  /// Synchronous, because this is a relay and not a queue: the engine's
  /// `state` turns `dirty` in the same turn as [requestSave], so a shell that
  /// rebuilds then shows the save as waiting to be pushed.
  final StreamController<void> _edits =
      StreamController<void>.broadcast(sync: true);
  bool _hasLocalChanges = false;

  WebworkDocumentSyncUnit({required this.store, required this.open});

  /// Makes the document's current state the one the loop pushes — the
  /// user's explicit save — and wakes the engine to run a cycle at once.
  /// Until it lands the document is `dirty` (saved, not yet pushed).
  @visibleForTesting
  void requestSave() {
    _hasLocalChanges = true;
    if (!_edits.isClosed) _edits.add(null);
  }

  /// The losers a pull produced that the next push writes to `.history/`
  /// (D28 §5): a save that does not run through [push] takes them along
  /// (`WebworkDocumentStore.save`'s `extraHistory`) and then calls
  /// [historyDelivered].
  Map<String, WebworkSection> get pendingHistory =>
      Map.unmodifiable(_pendingHistory);

  /// The [pendingHistory] reached `.history/` with a save made outside the
  /// loop.
  void historyDelivered() => _pendingHistory.clear();

  @override
  String get locator => open.locator;

  @override
  String? get head => open.head;

  @override
  set head(String? value) => open.head = value;

  @override
  TomStorage get storage => store.storageFor(open.locator);

  @override
  Stream<void> get edits => _edits.stream;

  /// True while a save is waiting to be pushed: [requestSave] was called, or
  /// a push did not land. An edit alone never sets it — unsaved work stays
  /// on the device until the user saves (D4 §4.3) — and neither does a
  /// document never committed: it reaches its storage by being saved.
  @override
  bool get hasLocalChanges => _hasLocalChanges;

  /// Folds the container into the open document as one `merge` group.
  ///
  /// A document that was level with what it last stored before the pull is
  /// level with the container after it — it holds nothing the container does
  /// not — so it is marked clean: a pull that brought in only other people's
  /// work is not unsaved work here. One that had local edits stays dirty, and
  /// the push that follows stores them.
  @override
  Future<List<TomSyncConflict>> pull(String remoteHead) async {
    final theirs = await store.codecFor(locator).read(storage, locator);
    final level = !open.document.dirty;
    final result = webworkMergeInto(
      open.document,
      theirs,
      base: open.base,
      locator: open.locator,
    );
    if (level) open.document.markClean();
    open.head = remoteHead;
    // The container holds `theirs`, and the merged document is derived from it
    // — so `theirs` is the ancestor the next merge classifies against.
    open.base = theirs;
    _pendingHistory.addAll(result.losersForHistory);
    return result.conflicts;
  }

  @override
  Future<List<TomSyncConflict>> push() async {
    // Cleared **before** the save serializes, so an edit that lands while the
    // commit is in flight sets it again and is sent by the next cycle; and
    // restored if the save does not land, because then nothing was carried.
    _hasLocalChanges = false;
    try {
      final result = await store.save(open, extraHistory: _pendingHistory);
      _pendingHistory.clear();
      return result.conflicts;
    } catch (_) {
      _hasLocalChanges = true;
      rethrow;
    }
  }

  @override
  Future<void> dispose() async {
    await _edits.close();
  }
}
