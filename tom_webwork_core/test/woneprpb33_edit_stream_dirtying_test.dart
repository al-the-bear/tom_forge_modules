/// woneprpb33, as amended by 06_woneb3 — the loop pushes **only what the
/// user saved** (D28 §3 as amended, D4 §4.3).
///
/// An edit makes a document unsaved — kept on the device by the autosave —
/// and the loop leaves it alone; an explicit save
/// (`WebworkDocumentSyncUnit.requestSave`) makes its state the one to push
/// and wakes a cycle. There is one route to "there is work to push", and it
/// is the user's Save.
///
/// The D-WONEPRP10-9 origin exclusion stays load-bearing: the pull's merge
/// rebuilds the document, and if its writes counted as work every cycle would
/// re-dirty what it had just settled. So the C group still holds: **the
/// loop's own writes must not look like work.**
library;

import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'package:tom_core_storage/testing.dart';
import 'support/section_fixtures.dart';
import 'support/sync_devices.dart';

void main() {
  // ── A — a save is what the loop pushes, and an edit alone is not ────────

  group('A: what the loop pushes', () {
    test('B33-1: a D2 §2.3 mutation alone leaves the engine clean: unsaved '
        'work stays on the device [0905]', () async {
      final remote = TomMemoryRemote();
      await seedRemote(remote);
      final device = await joinRemote(remote);
      addTearDown(device.engine.dispose);

      device.document.updateHeadline(idIntro, 'Renamed');

      expect(device.document.dirty, isTrue, reason: 'unsaved');
      expect(device.engine.state, TomSyncState.clean);
      expect(device.engine.needsCycle(device.open.head), isFalse);
      final commits = remote.commits.length;
      await device.engine.syncNow();
      expect(remote.commits, hasLength(commits), reason: 'nothing pushed');
    });

    test('B33-2: a save makes the engine dirty in the same turn and the '
        'next cycle pushes it [0905]', () async {
      final remote = TomMemoryRemote();
      await seedRemote(remote);
      final device = await joinRemote(remote);
      addTearDown(device.engine.dispose);

      device.document.updateHeadline(idIntro, 'Renamed');
      device.save();

      // Asserted with no `await` between the save and the read: a shell
      // rebuilds in the turn the save lands in.
      expect(
        device.engine.state,
        TomSyncState.dirty,
        reason: 'saved, not yet pushed',
      );
      await device.engine.syncNow();
      expect(device.engine.state, TomSyncState.clean);
      final other = await joinRemote(remote);
      addTearDown(other.engine.dispose);
      expect(other.document.sections[idIntro]!.headline, 'Renamed');
    });

    test('B33-3: a load-origin write does not dirty [0905]', () async {
      final remote = TomMemoryRemote();
      await seedRemote(remote);
      final device = await joinRemote(remote);
      addTearDown(device.engine.dispose);

      // What every store's read path and every fixture does.
      restateSection(device.document, idIntro, updated: at(4));

      expect(device.engine.state, TomSyncState.clean);
    });

    test('B33-4: an undo is unsaved work like any edit; saved, it is pushed '
        '[0905]', () async {
      final remote = TomMemoryRemote();
      await seedRemote(remote);
      final device = await joinRemote(remote);
      addTearDown(device.engine.dispose);

      final stack = WebworkUndoStack(device.document);
      device.document.updateHeadline(idIntro, 'Renamed');
      device.save();
      await device.engine.syncNow();
      expect(device.engine.state, TomSyncState.clean);

      await stack.undo();
      expect(device.engine.state, TomSyncState.clean, reason: 'not saved');
      device.save();
      expect(device.engine.state, TomSyncState.dirty);
    });

    test('B33-5: a document never committed reaches its storage only by a '
        'save [0905]', () async {
      final remote = TomMemoryRemote();
      final storage = TomMemoryStorage(remote);
      final store = WebworkDocumentStore(backends: [storage]);
      final device = Device.over(
        remote,
        WebworkOpenDocument(locator: locator, document: seedDoc()),
        storage: storage,
        store: store,
      );
      addTearDown(device.engine.dispose);

      expect(device.engine.state, TomSyncState.clean);
      expect(device.engine.needsCycle(null), isFalse);
      device.save();
      expect(device.engine.needsCycle(null), isTrue);
      await device.engine.syncNow();
      expect(device.open.head, isNotNull);
    });
  });

  // ── B — a save after a merge pushes the document the editor holds ────────

  group('B: the save follows the document', () {
    test(
      'B33-6: a save after a merge pushes the merged document [0905]',
      () async {
        final remote = TomMemoryRemote();
        final a = await seedRemote(remote);
        final b = await joinRemote(remote);
        addTearDown(a.engine.dispose);
        addTearDown(b.engine.dispose);

        a.edit(idIntro, 'a intro', when: at(1));
        await a.engine.syncNow();
        await b.engine.syncNow();
        expect(b.engine.state, TomSyncState.clean);

        b.document.updateHeadline(idTasks, 'After the merge');
        b.save();
        expect(b.engine.state, TomSyncState.dirty);
        await b.engine.syncNow();
        await a.engine.syncNow();
        expect(a.document.sections[idTasks]!.headline, 'After the merge');
      },
    );

    test('B33-7: a merge keeps the document object, so an editor holding it '
        'edits what a save pushes [0905]', () async {
      final remote = TomMemoryRemote();
      final a = await seedRemote(remote);
      final b = await joinRemote(remote);
      addTearDown(a.engine.dispose);
      addTearDown(b.engine.dispose);

      final before = b.document;
      a.edit(idIntro, 'a intro', when: at(1));
      await a.engine.syncNow();
      await b.engine.syncNow();
      expect(
        identical(before, b.document),
        isTrue,
        reason: 'the merge edits the open document in place (D2 §7)',
      );
      expect(before.sections[idIntro]!.content['text'], 'a intro');

      before.updateHeadline(idTasks, 'written after the merge');
      b.save();
      expect(b.engine.state, TomSyncState.dirty);
    });

    test(
      'B33-12: an unsaved document takes remote work in and stays '
      'unsaved; nothing of it is pushed (D28 §3 as amended) [0905]',
      () async {
        final remote = TomMemoryRemote();
        final a = await seedRemote(remote);
        final b = await joinRemote(remote);
        addTearDown(a.engine.dispose);
        addTearDown(b.engine.dispose);

        b.editUnsaved(idTasks, 'b tasks', when: at(2));
        a.edit(idIntro, 'a intro', when: at(1));
        await a.engine.syncNow();
        final commits = remote.commits.length;

        await b.engine.syncNow();
        expect(
          b.document.sections[idIntro]!.content['text'],
          'a intro',
          reason: 'pulled and merged into the working copy',
        );
        expect(b.document.sections[idTasks]!.content['text'], 'b tasks');
        expect(b.document.dirty, isTrue, reason: 'still unsaved');
        expect(remote.commits, hasLength(commits), reason: 'nothing pushed');
      },
    );
  });

  // ── C — the loop's own writes are not work (D-WONEPRP10-9) ───────────────

  group('C: a pull does not re-dirty', () {
    test(
      'B33-8: pulling another device\'s change leaves us clean [0905]',
      () async {
        final remote = TomMemoryRemote();
        final a = await seedRemote(remote);
        final b = await joinRemote(remote);
        addTearDown(a.engine.dispose);
        addTearDown(b.engine.dispose);

        a.edit(idIntro, 'a intro', when: at(1));
        a.addSection(text(idNotes, 'a notes', updated: at(1)));
        await a.engine.syncNow();

        // B has no local work at all: everything the cycle writes into B's
        // document is A's, arriving with origin `merge`.
        await b.engine.syncNow();

        expect(b.document.sections[idIntro]!.content['text'], 'a intro');
        expect(b.document.sections[idNotes], isNotNull);
        expect(
          b.engine.state,
          TomSyncState.clean,
          reason:
              'D-WONEPRP10-9: merge and load are the loop\'s own work '
              'coming back round',
        );
      },
    );

    test(
      'B33-9: a second cycle over an unchanged remote does nothing [0905]',
      () async {
        final remote = TomMemoryRemote();
        final a = await seedRemote(remote);
        final b = await joinRemote(remote);
        addTearDown(a.engine.dispose);
        addTearDown(b.engine.dispose);

        a.edit(idIntro, 'a intro', when: at(1));
        await a.engine.syncNow();
        await b.engine.syncNow();

        final commits = remote.commits.length;
        final head = b.open.head;
        await b.engine.syncNow();

        // The settling claim, stated as a cost: if the pull re-dirtied, every
        // cycle would push a document nobody edited and the loop would spend a
        // commit per tick forever.
        expect(b.engine.state, TomSyncState.clean);
        expect(remote.commits, hasLength(commits));
        expect(b.open.head, head);
        expect(b.engine.needsCycle(head), isFalse);
      },
    );

    test('B33-10: a settled conflict does not leave the loser side dirty '
        '[0905]', () async {
      final remote = TomMemoryRemote();
      final a = await seedRemote(remote);
      final b = await joinRemote(remote);
      addTearDown(a.engine.dispose);
      addTearDown(b.engine.dispose);

      // Both sides move off the base, and A's version is newer — so B's pull
      // overwrites B's *own* unpushed section. That is the merge's most
      // invasive write, and the one most likely to look like fresh local work.
      b.edit(idIntro, 'b intro', when: at(1));
      a.edit(idIntro, 'a intro', when: at(9));
      await a.engine.syncNow();

      await b.engine.syncNow();

      expect(b.document.sections[idIntro]!.content['text'], 'a intro');
      expect(
        b.engine.conflicts,
        hasLength(1),
        reason: 'the divergence is reported…',
      );
      expect(b.engine.state, TomSyncState.conflicted);
      b.engine.clearConflicts();
      expect(
        b.engine.state,
        TomSyncState.clean,
        reason:
            '…but reviewing it leaves nothing to push: the section B '
            'now holds is the one the remote already has',
      );
    });

    test('B33-11: local work made *before* a pull survives it [0905]', () async {
      final remote = TomMemoryRemote();
      final a = await seedRemote(remote);
      final b = await joinRemote(remote);
      addTearDown(a.engine.dispose);
      addTearDown(b.engine.dispose);

      a.edit(idIntro, 'a intro', when: at(1));
      await a.engine.syncNow();

      // The exclusion must not be a blanket "ignore everything during a
      // cycle": B's own edit is real work, and the same cycle has to carry it.
      b.edit(idTasks, 'b tasks', when: at(2));
      await b.engine.syncNow();

      expect(b.engine.state, TomSyncState.clean);
      await a.engine.syncNow();
      expect(a.document.sections[idTasks]!.content['text'], 'b tasks');
    });
  });
}
