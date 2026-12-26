/// woneprpc119 — a document that has never been pushed reads as pending once
/// the user saved it, and not before.
///
/// D28 §3 (amended by 03a_woneb8): `dirty` means **saved but not yet pushed**.
/// A document created in memory is unsaved work (D4 §4.3) — the dirty-state
/// field and its local copy say so — but the sync indicator does not call it
/// pending, because the loop pushes nothing the user has not saved. Once it is
/// saved it is pending until a cycle lands it.
///
/// What the **user** is shown is asserted here, not in core: the shell caches
/// each engine's status in `WebworkSyncController` and computes the workspace
/// aggregate separately from the per-document one — three places the answer
/// could be lost between the unit and the line of text a person reads.
///
/// The fixtures deliberately do **not** use `woneprp12`'s `opened()` helper,
/// which supplies `head: 'h0'`: the missing head is what says "the remote has
/// never seen this".
library;

import 'package:tom_core_sync/tom_core_sync.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const idRoot = '00000000-0000-4000-8000-000000000119';
const locA = 'mem:/library/a.webwork';
const locB = 'mem:/library/b.webwork';

WebworkDocument doc() {
  final d = WebworkDocument.of(
    rootId: idRoot,
    sections: [
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    ],
  );
  d.markClean();
  return d;
}

/// A document the user has just created: in memory, never committed anywhere.
///
/// **No `head`** — that is the whole fixture. The absence is what says "the
/// remote has never seen this", and it is the clause under test.
WebworkOpenDocument created(String locator) =>
    WebworkOpenDocument(locator: locator, document: doc());

/// The explicit Save as the loop sees it: the document's current state is
/// the one it pushes (D28 §3).
void save(TomSyncScheduler scheduler, String locator) =>
    (scheduler.engineFor(locator)!.unit as WebworkDocumentSyncUnit)
        .requestSave();

WebworkSyncController newController(
  TomSyncScheduler scheduler,
  TomStorage storage,
) => WebworkSyncController(
  scheduler: scheduler,
  journal: TomMemoryCommitJournal(),
  documentStore: WebworkDocumentStore(backends: [storage]),
);

void main() {
  late TomSyncScheduler scheduler;
  late TomMemoryStorage storage;
  late WebworkSyncController controller;

  setUp(() {
    scheduler = TomSyncScheduler();
    // Accepts commits, so a cycle can actually succeed: half of this property
    // is that the pending state *clears* once the document has landed.
    storage = TomMemoryStorage(TomMemoryRemote());
    controller = newController(scheduler, storage);
  });

  tearDown(() async {
    controller.dispose();
    await scheduler.dispose();
  });

  // ───────────────────────────────────────────────────────────────────────
  group('A a never-committed document is unsaved, and pending once saved', () {
    test('WONEPRPC119-1: on arrival the indicator does not call it pending; '
        'saved, it does [0923]', () async {
      controller.track(created(locA));
      expect(
        controller.statusFor(locA)?.state,
        TomSyncState.clean,
        reason: 'unsaved work is not pushed, so it is not pending (D28 §3)',
      );

      save(scheduler, locA);
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.statusFor(locA)?.state,
        TomSyncState.dirty,
        reason: 'saved and never pushed: the remote has none of it',
      );
    });

    test(
      'WONEPRPC119-2: and the workspace aggregate counts it [0923]',
      () async {
        // The aggregate is computed separately from the per-document status,
        // so one being right does not make the other right.
        controller.track(created(locA));
        expect(controller.aggregate.dirtyDocuments, 0);

        save(scheduler, locA);
        await Future<void>.delayed(Duration.zero);
        expect(controller.aggregate.documentCount, 1);
        expect(controller.aggregate.dirtyDocuments, 1);
        expect(controller.aggregate.state, TomSyncState.dirty);
      },
    );

    test('WONEPRPC119-3: one saved new document makes a clean workspace '
        'pending [0923]', () async {
      // A workspace is not "synced" because most of it is. `locB` arrives
      // with a head, as an opened document does.
      controller.track(
        WebworkOpenDocument(locator: locB, document: doc(), head: 'h0'),
      );
      controller.track(created(locA));
      expect(controller.aggregate.state, TomSyncState.clean);

      save(scheduler, locA);
      await Future<void>.delayed(Duration.zero);
      expect(controller.aggregate.dirtyDocuments, 1);
      expect(controller.aggregate.state, TomSyncState.dirty);
    });
  });

  // ───────────────────────────────────────────────────────────────────────
  group('B and it clears once the document has landed', () {
    test(
      'WONEPRPC119-4: after one successful cycle both go clean [0923]',
      () async {
        // Without this the first assertions would also pass for an indicator
        // permanently stuck on "pending", which is a different bug with the
        // same first symptom.
        controller.track(created(locA));
        save(scheduler, locA);
        await Future<void>.delayed(Duration.zero);
        expect(controller.statusFor(locA)?.state, TomSyncState.dirty);

        await controller.syncNow(locator: locA);

        expect(
          storage.remote.commits.length,
          1,
          reason: 'the cycle really pushed',
        );
        expect(controller.statusFor(locA)?.state, TomSyncState.clean);
        expect(controller.aggregate.state, TomSyncState.clean);
        expect(controller.aggregate.dirtyDocuments, 0);
      },
    );

    test('WONEPRPC119-6: an edited and saved document also goes clean '
        '[0923]', () async {
      // A document already on the remote, edited and saved: the push has to
      // clear the save flag, or it would read pending forever.
      final open = WebworkOpenDocument(
        locator: locA,
        document: doc(),
        head: 'h0',
      );
      controller.track(open);
      expect(controller.statusFor(locA)?.state, TomSyncState.clean);

      open.document.updateHeadline(idRoot, 'Renamed');
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.statusFor(locA)?.state,
        TomSyncState.clean,
        reason: 'an edit alone is unsaved, not pending',
      );
      save(scheduler, locA);
      // One turn: the controller's cached status refreshes on the engine's
      // status stream, which is deliberately async.
      await Future<void>.delayed(Duration.zero);
      expect(controller.statusFor(locA)?.state, TomSyncState.dirty);

      await controller.syncNow(locator: locA);

      expect(storage.remote.commits.length, 1);
      expect(controller.statusFor(locA)?.state, TomSyncState.clean);
      expect(controller.aggregate.state, TomSyncState.clean);
    });

    test('WONEPRPC119-5: a document that was already on the remote starts '
        'clean [0923]', () async {
      // The anti-vacuity case: tracking alone pushes nothing.
      controller.track(
        WebworkOpenDocument(locator: locA, document: doc(), head: 'h0'),
      );

      expect(controller.statusFor(locA)?.state, TomSyncState.clean);
      expect(controller.aggregate.state, TomSyncState.clean);
      expect(storage.remote.commits.length, 0);
    });
  });
}
