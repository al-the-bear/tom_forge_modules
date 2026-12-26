import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_sync/tom_core_sync.dart' show TomSyncConflict;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../keys/key_controller.dart';

/// Orchestrates the document lifecycle (spec_app_shell §4) over the core
/// storage layer and the P8 key flow: create a new document, open an existing
/// one, and save it.
///
/// It owns no IO of its own. Every read and every write goes through a
/// [WebworkDocumentStore], which means format (bundle / ZIP / KDBX) and
/// transport (local filesystem / GitHub) are chosen independently by the
/// locator, and every save is one changeset committed under compare-and-swap.
/// The shell therefore gets the same conflict semantics on a local folder as
/// on a shared repository, rather than "last writer wins" on one and a merge on
/// the other.
///
/// It also owns no *choice* of backend. [backends] is required rather than
/// defaulted, because D3 §5 gives desktop a local filesystem and web GitHub
/// alone: a default here would be a platform decision taken in the shell, which
/// is the one place that must not fork per platform. The composition root
/// decides and the shell is told.
///
/// The same holds for **codecs**. The shell registers none of its own: the
/// encrypted codec lives behind `tom_webwork_kdbx.dart`, which a build that
/// registers no KDBX codec must be able to leave unlinked, so a root that
/// wants `.webwork.kdbx` documents passes the KDBX codec in [codecs]. Left
/// empty, the store serves plaintext bundles only and **refuses an encrypted
/// locator by name** ("No document codec handles … containers") — a root that
/// forgot the codec finds out at the first open, not by silence.
///
/// **Unsaved work stays on the device** (D4 §4.3): with [localCopies] an open
/// applies the document's local copy, the autosave's record of its unsaved
/// changes, and a successful save drops it.
class WebworkLifecycleController {
  final WebworkDocumentStore store;
  final WebworkKeyController keys;

  /// The device-local copies of documents with unsaved changes, over the
  /// medium the composition root gives ([localCopiesMedium]): the app-support
  /// directory on the desktop, IndexedDB in the browser. Null: none are kept
  /// (a host with no device storage).
  final WebworkLocalCopies? localCopies;

  /// The conflicts applying a local copy on open could not settle (the
  /// copy's changes met remote work saved since), for the shell to record as
  /// a sync merge's are (D28 §8).
  void Function(String locator, List<TomSyncConflict> conflicts)?
  onLocalCopyConflicts;

  /// A local copy that could not be read on open (damaged, or written under
  /// a key another app has since changed): the stored document opened
  /// without it and the copy was set aside, for the shell to say so (D4
  /// §4.3). [error] is the reason, for its type.
  void Function(String locator, Object error)? onLocalCopyUnreadable;

  factory WebworkLifecycleController({
    required WebworkKeyController keys,
    required List<TomStorage> backends,
    List<WebworkDocumentCodec> codecs = const [],
    WebworkDocumentStore? store,
    TomBundleMedium? localCopiesMedium,
    TomDiagnostics diagnostics = const TomNullDiagnostics(),
  }) => WebworkLifecycleController._(
    keys,
    store ??
        WebworkDocumentStore(
          backends: backends,
          codecs: codecs,
          diagnostics: diagnostics,
        ),
    localCopiesMedium,
  );

  WebworkLifecycleController._(
    this.keys,
    this.store,
    TomBundleMedium? localCopiesMedium,
  ) : localCopies = localCopiesMedium == null
          ? null
          : WebworkLocalCopies(medium: localCopiesMedium, store: store);

  // ── Create ────────────────────────────────────────────────────────────────

  /// Builds a fresh, empty document with a single root container section
  /// titled [title] (spec_app_shell §4.1, create dialog W10).
  ///
  /// Nothing is written — [create] does that, once the user has chosen where.
  /// [categories] are the D3 §1.2 roaming `preferences` group's default
  /// categories, stamped on the root (D1 §5.1).
  ///
  /// **Required rather than defaulted**, although an empty list is the
  /// ordinary case. A default would let a composition root forget to pass them
  /// and leave the setting editable, saved, and silently doing nothing — which
  /// is the state the group was in before anything read it, dressed up as a
  /// working feature. There are two roots; a compile error in each is cheaper
  /// than one of them being wrong.
  ///
  /// With [section] the document is a **quick-start document** (D4 §2.1): its
  /// root holds one section of that type, [sectionId], headed [title] like
  /// the root — part of the initial state as the root is.
  WebworkDocument newDocument({
    required String title,
    required String rootId,
    required List<String> categories,
    WebworkBodyKind? section,
    String? sectionId,
  }) {
    if (section != null && sectionId == null) {
      throw ArgumentError('A quick-start section needs its id');
    }
    // Constructed, not created: the root of a brand-new document is the
    // document's initial *state*, not a mutation of it. Creating it as a user
    // edit would leave the document dirty and push an inverse whose undo would
    // remove the root — an undo step for a document the user has not edited
    // yet, ending in a document with no root at all.
    return WebworkDocument.of(
      rootId: rootId,
      sections: [
        WebworkSection(
          id: rootId,
          headline: title,
          type: WebworkBodyKind.container,
          categories: categories,
          children: [if (section != null) WebworkChild.slot(sectionId!)],
        ),
        if (section != null)
          WebworkSection(id: sectionId!, headline: title, type: section),
      ],
    );
  }

  /// Writes [document] to [locator] for the first time, failing if a container
  /// is already there.
  Future<WebworkOpenDocument> create(
    String locator,
    WebworkDocument document,
  ) async {
    final open = WebworkOpenDocument(locator: locator, document: document);
    await store.save(open, step: WebworkStorageStep.create);
    return open;
  }

  // ── Open ────────────────────────────────────────────────────────────────

  /// Opens the document at [locator], pinning the revision the next save
  /// compares against.
  ///
  /// For KDBX the P8 key flow applies: a [TomKeyRequiredException] means no
  /// configured key opened the file, so the caller prompts (W11) and retries.
  ///
  /// A local copy of the document's unsaved changes (D4 §4.3) is applied to
  /// what the storage holds: three-way merged against what the copy was made
  /// on top of, so work saved elsewhere since is kept; the document is then
  /// unsaved again, exactly as it was left.
  Future<WebworkOpenDocument> open(String locator) async {
    final open = await store.open(locator);
    final copies = localCopies;
    if (copies == null) return open;
    final List<TomSyncConflict>? conflicts;
    try {
      conflicts = await copies.applyTo(open);
    } catch (error) {
      // An unreadable copy never stands between the user and the stored
      // document: it opens, and the copy is kept aside until Start fresh.
      await copies.setAside(locator);
      onLocalCopyUnreadable?.call(locator, error);
      return open;
    }
    if (conflicts != null && conflicts.isNotEmpty) {
      onLocalCopyConflicts?.call(locator, conflicts);
    }
    return open;
  }

  // ── Save ────────────────────────────────────────────────────────────────

  /// Saves [open] as one atomic commit, converging with any concurrent save.
  ///
  /// The handle is advanced to the new revision, and — if the save had to
  /// merge — the concurrent changes were folded into its `document` in place,
  /// as one undoable entry (D2 §7), so the shell is already showing what
  /// landed.
  ///
  /// The only way a document reaches its storage (D4 §4.3): one commit per
  /// call. [extraHistory] is what a background pull left for the next push to
  /// keep in `.history/` (D28 §5). A save that lands drops the document's
  /// local copy; one that throws keeps it.
  Future<WebworkSaveResult> save(
    WebworkOpenDocument open, {
    TomCommitProgressSink? onProgress,
    Map<String, WebworkSection> extraHistory = const {},
  }) async {
    final result = await store.save(
      open,
      onProgress: onProgress,
      extraHistory: extraHistory,
    );
    await localCopies?.drop(open.locator);
    return result;
  }

  // ── Save as ─────────────────────────────────────────────────────────────

  /// Writes [open]'s document, as it is in memory, to a new container at
  /// [target] in [target]'s format (D4 §4.4, D1 §9). [open] and its container
  /// are not touched; the result carries the handle the document goes on
  /// under. See [WebworkDocumentStore.convert].
  ///
  /// The unsaved work goes with the document (D4 §4.3): written to [target],
  /// it is saved there, so the source's local copy is dropped.
  Future<WebworkConversionResult> convert(
    WebworkOpenDocument open,
    String target, {
    TomCommitProgressSink? onProgress,
  }) async {
    final result = await store.convert(open, target, onProgress: onProgress);
    await localCopies?.drop(open.locator);
    return result;
  }

  void close() => store.close();
}
