/// The two Webwork sync units: a document (D1) and a folder's collaboration
/// sidecar (D11).
///
/// The D28 §9 loop is `tom_core_sync`'s [TomSyncEngine], which converges a
/// [TomSyncUnit] and never knows which kind it has — so a sidecar converges
/// through **the same loop** as a document, with its own head, state and
/// cadence. What is Webwork's is here: how each unit reads, merges (D1 §8.3
/// per section, D11 §7.2 per annotation item) and commits its container.
library;

import 'package:tom_core_sync/tom_core_sync.dart';
import 'dart:async';

import 'package:tom_core_storage/tom_core_storage.dart';

import '../model/change_event.dart';
import '../model/section.dart';
import '../storage/document_store.dart';
import '../store/merge.dart';

/// A document (D1) as a sync unit.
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

  /// Synchronous, because this is a relay and not a queue.
  ///
  /// D2 §8.2 delivers change events synchronously, in mutation order. A relay
  /// that added a microtask would leave the engine's `state` one turn behind
  /// the document's actual content — so a shell that rebuilds in the same turn
  /// as the mutation (which is what a Flutter editor does) paints `clean` over
  /// a document that is already dirty. The engine does no work in the listener
  /// beyond flipping a flag and publishing a status on its own **async**
  /// controller, so nothing here re-enters a mutation.
  final StreamController<void> _edits =
      StreamController<void>.broadcast(sync: true);
  StreamSubscription<WebworkChangeEvent>? _source;
  bool _hasLocalChanges = false;

  WebworkDocumentSyncUnit({required this.store, required this.open}) {
    _bind();
  }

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

  /// True once a `user`/`undo` change has arrived — **or** while the document
  /// has never been committed at all.
  ///
  /// The second clause is not a convenience. A document created in memory and
  /// handed to an engine has no revision on the remote it could be equal to, so
  /// every byte of it is work the remote does not have; without this it would
  /// sit `clean`, never satisfy [TomSyncEngine.needsCycle], and never
  /// reach the remote — the silent-loss failure the change stream exists to
  /// prevent. It used to be papered over by callers reaching for
  /// `markEdited()` by hand, which is precisely the second write path seam S8
  /// forbids.
  @override
  bool get hasLocalChanges => _hasLocalChanges || open.head == null;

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

  /// Subscribes to the document's change stream (D2 §8.2), which is the only
  /// change-propagation channel in the model — so the loop learns about an edit
  /// the same way the search index and the TOC do.
  ///
  /// `merge` and `load` events are excluded: those are the loop's own work
  /// coming back round, and treating them as local edits would make every pull
  /// re-dirty the document and the loop never settle.
  void _bind() {
    _source = open.document.changes.listen((event) {
      if (event.origin == WebworkChangeOrigin.user ||
          event.origin == WebworkChangeOrigin.undo) {
        _hasLocalChanges = true;
        if (!_edits.isClosed) _edits.add(null);
      }
    });
  }

  @override
  Future<void> dispose() async {
    unawaited(_source?.cancel());
    _source = null;
    await _edits.close();
  }
}
