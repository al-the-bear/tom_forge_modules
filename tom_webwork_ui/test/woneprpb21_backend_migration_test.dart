/// woneprpb21 — switching a folder's annotation backend, from the UI (D11 §5).
///
/// `tomMigrateAnnotations` has copied buckets between backends since D11 landed,
/// and `tomRetireMigrationSource` now retires the source. Neither had a caller, so
/// a folder pinned to the wrong backend was stuck: §5 forbids reading both at
/// once — precisely so a half-switched folder cannot show each caller half its
/// annotations — which makes "unreachable", not "inconvenient", the state of
/// everything that accumulated under the old backend.
///
/// The shape of the action is forced by two facts that pull in opposite
/// directions:
///
/// 1. §5 says the copy is **reported** and retiring the source is a **separate**
///    step, because the report is what makes retirement verifiable. So the two
///    cannot be one call — there has to be a gap the operator reads across.
/// 2. Annotations are live. Anything written *into* that gap must land in the
///    backend the folder is switching **to**; a write that lands in the store
///    about to be retired is lost by the very act that was supposed to be safe.
///
/// Those together settle the design: the **swap happens at copy time**, not at
/// retirement time. `beginMigration` copies, makes the target the folder's live
/// store, and hands back a handle whose *only* remaining acts are `retireSource`
/// and `abandon`. An un-retired source is inert — nothing reads it, because the
/// backend a folder resolves to comes from the §5 settings pin and not from §4.1
/// discovery — so abandoning is safe and retiring is unhurried.
///
/// The pin is the third thing that has to move, and it is easy to miss:
/// `tomResolveAnnotationBackend` reads `settings.backendFor(folder)`, so a switch
/// that does not write the pin is undone by the next restart — which would then
/// resolve to a backend whose store had just been retired.
library;
// Section references: D11

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'support/durable_annotation_store.dart';

const _doc = 'github:al-the-bear/docs/handbook.webwork.kdbx';
const _folder = 'github:al-the-bear/docs';
const _idIntro = '11111111-1111-4111-8111-111111111111';
const _idTasks = '22222222-2222-4222-8222-222222222222';

/// Tap [key] and let the action it starts finish.
///
/// A plain tap and a settle, on the test's own clock. That is enough because
/// nothing on the path from the button to the report awaits a subscription's
/// `cancel()`: the future a cancel returns never completes under this clock,
/// and one awaited cancel is all it takes for the flow to stop where it stands
/// while `pumpAndSettle` returns as if it had finished. A store's `dispose()`,
/// which the retirement does await, closes a stream controller, and that
/// completes here (`woneprpd20_store_release_test.dart` holds both facts).
Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

TomComment _comment(String id, String body) => TomComment(
  id: id,
  author: 'alexis',
  created: DateTime.utc(2026, 1, 2, 3, 4),
  body: body,
);

TomAnnotatedTodo _todo(String id) => TomAnnotatedTodo(
  item: TomItem(
    id: id,
    headline: 'ship it',
    created: DateTime.utc(2026),
    author: 'alexis',
  ),
);

void main() {
  late List<FakeDurableAnnotationStore> built;
  late List<TomCollaborationSettings> written;
  late bool persistSucceeds;

  /// What the backends have on disk, shared by every store built in one test —
  /// so a re-opened folder finds what the previous store flushed.
  late Map<String, Map<String, TomAnchorAnnotations>> durable;

  TomAnnotationController controllerFor({TomCollaborationSettings? settings}) =>
      TomAnnotationController(
        scopeFor: webworkAnnotationScopeFor,
        settings: settings ?? TomCollaborationSettings(),
        createStore: (scope, backend, form) {
          final store = FakeDurableAnnotationStore(scope, backend, durable);
          built.add(store);
          return TomAnnotationStoreResult(store);
        },
        persistSettings: (next) async {
          written.add(next);
          return persistSucceeds;
        },
      );

  /// The store currently serving [_folder], as the shell sees it.
  FakeDurableAnnotationStore live(TomAnnotationController controller) =>
      controller.storeFor(_doc)! as FakeDurableAnnotationStore;

  setUp(() {
    built = [];
    written = [];
    durable = {};
    persistSucceeds = true;
  });

  group('woneprpb21 what the action can offer (D11 §5)', () {
    test('a github folder reports both backends, issues active', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final scope = webworkAnnotationScopeFor(_doc);

      expect(controller.backendOf(scope), TomAnnotationBackend.githubIssues);
      expect(
        controller.backendsAvailableTo(scope),
        // Order is the preference order `tomAvailableBackends` states, and the UI
        // shows it as offered rather than sorting it into its own opinion.
        [TomAnnotationBackend.githubIssues, TomAnnotationBackend.sidecar],
      );
      controller.dispose();
    });

    test('a local folder can only ever offer the sidecar', () async {
      final controller = controllerFor();
      await controller.retain('/docs/handbook.webwork.kdbx');
      final scope = webworkAnnotationScopeFor('/docs/handbook.webwork.kdbx');

      expect(controller.backendOf(scope), TomAnnotationBackend.sidecar);
      expect(controller.backendsAvailableTo(scope), [
        TomAnnotationBackend.sidecar,
      ]);
      controller.dispose();
    });

    test(
      'a closed folder has no active backend and offers nothing to switch',
      () async {
        final controller = controllerFor();
        final scope = webworkAnnotationScopeFor(_doc);
        expect(controller.backendOf(scope), isNull);
        // What the *scope* could serve is still answerable — it is a property of
        // the locator, not of anything being open — but there is nothing to
        // migrate from, which `beginMigration` is what refuses.
        expect(controller.backendsAvailableTo(scope), hasLength(2));
        await expectLater(
          controller.beginMigration(
            scope: scope,
            to: TomAnnotationBackend.sidecar,
          ),
          throwsA(isA<StateError>()),
        );
        controller.dispose();
      },
    );

    test('migrating to the backend already in use is refused', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      await expectLater(
        controller.beginMigration(
          scope: webworkAnnotationScopeFor(_doc),
          to: TomAnnotationBackend.githubIssues,
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(built, hasLength(1), reason: 'no target store was built');
      controller.dispose();
    });

    test('migrating to a backend the scope cannot serve is refused', () async {
      final controller = controllerFor();
      await controller.retain('/docs/handbook.webwork.kdbx');
      await expectLater(
        controller.beginMigration(
          scope: webworkAnnotationScopeFor('/docs/handbook.webwork.kdbx'),
          to: TomAnnotationBackend.githubIssues,
        ),
        throwsA(isA<TomAnnotationBackendUnavailable>()),
      );
      controller.dispose();
    });
  });

  group('woneprpb21 the copy, and what it reports', () {
    test('every kind is carried across and counted', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await source.addComment(_idIntro, _comment('c-1', 'first'));
      await source.addComment(_idIntro, _comment('c-2', 'second'));
      await source.addTodo(_idTasks, _todo('t-1'));

      final migration = await controller.beginMigration(
        scope: webworkAnnotationScopeFor(_doc),
        to: TomAnnotationBackend.sidecar,
      );

      expect(migration.from, TomAnnotationBackend.githubIssues);
      expect(migration.to, TomAnnotationBackend.sidecar);
      expect(migration.report.anchorCount, 2);
      expect(migration.report.comments, 2);
      expect(migration.report.todos, 1);
      expect(migration.report.appointments, 0);
      expect(migration.report.skipped, isEmpty);
      controller.dispose();
    });

    test(
      'the copy swaps the live store, so later writes land in the TARGET',
      () async {
        // The load-bearing rule. §5 wants a gap between the report and the
        // retirement; a live folder writes into gaps.
        final controller = controllerFor();
        await controller.retain(_doc);
        final source = live(controller);
        await source.addComment(_idIntro, _comment('c-1', 'before'));

        await controller.beginMigration(
          scope: webworkAnnotationScopeFor(_doc),
          to: TomAnnotationBackend.sidecar,
        );

        final target = live(controller);
        expect(target, isNot(same(source)));
        expect(target.backend, TomAnnotationBackend.sidecar);

        await target.addComment(_idIntro, _comment('c-2', 'during the gap'));
        expect(target.annotationsFor(_idIntro).comments.map((c) => c.id), [
          'c-1',
          'c-2',
        ]);
        expect(source.annotationsFor(_idIntro).comments.map((c) => c.id), [
          'c-1',
        ], reason: 'the write did not reach the store about to be retired');
        controller.dispose();
      },
    );

    test('the copy retires nothing', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await source.addComment(_idIntro, _comment('c-1', 'first'));

      final migration = await controller.beginMigration(
        scope: webworkAnnotationScopeFor(_doc),
        to: TomAnnotationBackend.sidecar,
      );

      expect(source.retirements, 0);
      expect(source.disposals, 0, reason: 'still readable while it is judged');
      expect(migration.isSettled, isFalse);
      controller.dispose();
    });

    test(
      'the pin is written, so a restart resolves to the new backend',
      () async {
        final controller = controllerFor();
        await controller.retain(_doc);
        final migration = await controller.beginMigration(
          scope: webworkAnnotationScopeFor(_doc),
          to: TomAnnotationBackend.sidecar,
        );

        expect(migration.pinPersisted, isTrue);
        expect(written, hasLength(1));
        expect(
          written.single.backendFor(_folder),
          TomAnnotationBackend.sidecar,
        );
        // And live, so a second document opened in this folder right now joins
        // the target rather than resolving back to the source.
        expect(
          controller.settings.backendFor(_folder),
          TomAnnotationBackend.sidecar,
        );
        controller.dispose();
      },
    );

    test('a pin that could not be written is reported, not swallowed', () async {
      // D3 §1.3 allows no plaintext settings copy, so before a P8 key exists
      // there is nowhere to write one. The switch is still live — refusing it
      // would strand the folder — but a switch that will not survive a restart
      // is a different promise, and only the panel can say so.
      persistSucceeds = false;
      final controller = controllerFor();
      await controller.retain(_doc);
      final migration = await controller.beginMigration(
        scope: webworkAnnotationScopeFor(_doc),
        to: TomAnnotationBackend.sidecar,
      );

      expect(migration.pinPersisted, isFalse);
      expect(live(controller).backend, TomAnnotationBackend.sidecar);
      controller.dispose();
    });

    test('a second migration while one is pending is refused', () async {
      // Two pending migrations would mean two un-retired sources for one
      // folder, and the second `beginMigration` would drop the first source's
      // handle — the one thing that makes it retirable.
      final controller = controllerFor();
      await controller.retain(_doc);
      final scope = webworkAnnotationScopeFor(_doc);
      await controller.beginMigration(
        scope: scope,
        to: TomAnnotationBackend.sidecar,
      );
      await expectLater(
        controller.beginMigration(
          scope: scope,
          to: TomAnnotationBackend.githubIssues,
        ),
        throwsA(isA<StateError>()),
      );
      controller.dispose();
    });
  });

  group('woneprpb21 retiring is a SECOND, separate act (D11 §5)', () {
    test(
      'retireSource retires exactly the source and leaves the target',
      () async {
        final controller = controllerFor();
        await controller.retain(_doc);
        final source = live(controller);
        await source.addComment(_idIntro, _comment('c-1', 'first'));

        final migration = await controller.beginMigration(
          scope: webworkAnnotationScopeFor(_doc),
          to: TomAnnotationBackend.sidecar,
        );
        final target = live(controller);

        await migration.retireSource(heldSections: const {_idIntro, _idTasks});

        expect(source.retirements, 1);
        expect(
          source.disposals,
          1,
          reason: 'nothing reads it after retirement',
        );
        expect(target.retirements, 0);
        expect(target.disposals, 0);
        expect(migration.isSettled, isTrue);
        expect(target.annotationsFor(_idIntro).comments.map((c) => c.id), [
          'c-1',
        ]);
        expect(controller.pendingMigration(source.scope), isNull);
        controller.dispose();
      },
    );

    test('retiring twice is a no-op, not a second retirement', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      final migration = await controller.beginMigration(
        scope: webworkAnnotationScopeFor(_doc),
        to: TomAnnotationBackend.sidecar,
      );
      await migration.retireSource(heldSections: const {_idIntro, _idTasks});
      await migration.retireSource(heldSections: const {_idIntro, _idTasks});
      expect(source.retirements, 1);
      controller.dispose();
    });

    test(
      'abandon leaves the source un-retired but still switches the folder',
      () async {
        // An un-retired source is inert: the backend a folder resolves to comes
        // from the §5 pin, not from §4.1 discovery, so nothing will read it. That
        // is what makes abandoning a safe answer to "I have not read the report
        // yet" rather than a half-state.
        final controller = controllerFor();
        await controller.retain(_doc);
        final source = live(controller);
        final migration = await controller.beginMigration(
          scope: webworkAnnotationScopeFor(_doc),
          to: TomAnnotationBackend.sidecar,
        );

        await migration.abandon();

        expect(source.retirements, 0);
        expect(source.disposals, 1, reason: 'released, but not destroyed');
        expect(live(controller).backend, TomAnnotationBackend.sidecar);
        expect(migration.isSettled, isTrue);
        controller.dispose();
      },
    );

    test(
      'closing the folder abandons a pending migration, never retires it',
      () async {
        final controller = controllerFor();
        await controller.retain(_doc);
        final source = live(controller);
        final target = await controller
            .beginMigration(
              scope: webworkAnnotationScopeFor(_doc),
              to: TomAnnotationBackend.sidecar,
            )
            .then((_) => live(controller));

        await controller.release(_doc);

        expect(source.disposals, 1);
        expect(
          source.retirements,
          0,
          reason: 'closing a document is not a judgement about a migration',
        );
        expect(target.disposals, 1);
        controller.dispose();
      },
    );

    test('disposing the controller does the same', () async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await controller.beginMigration(
        scope: webworkAnnotationScopeFor(_doc),
        to: TomAnnotationBackend.sidecar,
      );
      controller.dispose();
      await pumpEventQueue();
      expect(source.disposals, 1);
      expect(source.retirements, 0);
    });
  });

  group('woneprpb21 an interrupted migration re-runs safely', () {
    test(
      're-running before retirement reports the overlap and changes nothing',
      () async {
        // The id-keyed skip in `tomMigrateAnnotations` is what makes this safe. The
        // UI must not undo it — by regenerating ids, say — so the assertion is on
        // the *second* report: everything skipped, nothing added.
        final controller = controllerFor();
        await controller.retain(_doc);
        final source = live(controller);
        await source.addComment(_idIntro, _comment('c-1', 'first'));
        await source.addTodo(_idTasks, _todo('t-1'));
        await source.flush();

        final scope = webworkAnnotationScopeFor(_doc);
        final first = await controller.beginMigration(
          scope: scope,
          to: TomAnnotationBackend.sidecar,
        );
        expect(first.report.total, 2);

        // The operator did not retire — the app was closed, or they abandoned and
        // tried again. The source is therefore still on disk, and so is the
        // half-verified copy in the target: that pair *is* an interrupted
        // migration, and the re-run has to be safe against exactly it.
        await first.abandon();
        await controller.release(_doc);
        controller.adoptSettings(
          controller.settings.withBackend(_folder, null),
        );
        await controller.retain(_doc);
        expect(
          live(controller).annotationsFor(_idIntro).comments.map((c) => c.id),
          ['c-1'],
          reason: 'the un-retired source survived the close',
        );

        final second = await controller.beginMigration(
          scope: scope,
          to: TomAnnotationBackend.sidecar,
        );

        expect(second.report.total, 0, reason: 'nothing new was added');
        expect(second.report.skipped, hasLength(2));
        expect(
          live(controller).annotationsFor(_idIntro).comments.map((c) => c.id),
          ['c-1'],
          reason: 'no duplicate under a regenerated id',
        );
        controller.dispose();
      },
    );
  });

  group('woneprpb21 the folder-level action, on screen', () {
    testWidgets('names the active backend and offers the other', (
      tester,
    ) async {
      final controller = controllerFor();
      await controller.retain(_doc);
      await tester.pumpWidget(_host(controller));

      expect(find.textContaining('GitHub Issues'), findsWidgets);
      expect(find.byKey(const Key('tom-migrate-target')), findsOneWidget);
      expect(find.byKey(const Key('tom-migrate-run')), findsOneWidget);
      // Nothing to retire until something has been copied.
      expect(find.byKey(const Key('tom-migrate-retire')), findsNothing);
      controller.dispose();
    });

    testWidgets('runs the migration and shows the report BEFORE retiring', (
      tester,
    ) async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await source.addComment(_idIntro, _comment('c-1', 'first'));
      await tester.pumpWidget(_host(controller));

      await _press(tester, 'tom-migrate-run');

      expect(find.textContaining('1 comment'), findsOneWidget);
      expect(source.retirements, 0, reason: 'the report comes first');
      expect(find.byKey(const Key('tom-migrate-retire')), findsOneWidget);
      controller.dispose();
    });

    testWidgets('retiring takes a second, explicit confirmation', (
      tester,
    ) async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await source.addComment(_idIntro, _comment('c-1', 'first'));
      await tester.pumpWidget(_host(controller));

      await _press(tester, 'tom-migrate-run');
      await _press(tester, 'tom-migrate-retire');

      expect(source.retirements, 0, reason: 'the tap opened a confirmation');
      expect(find.byKey(const Key('tom-migrate-confirm')), findsOneWidget);

      await _press(tester, 'tom-migrate-confirm');
      expect(source.retirements, 1);
      controller.dispose();
    });

    testWidgets('and the confirmation can be declined', (tester) async {
      final controller = controllerFor();
      await controller.retain(_doc);
      final source = live(controller);
      await source.addComment(_idIntro, _comment('c-1', 'first'));
      await tester.pumpWidget(_host(controller));

      await _press(tester, 'tom-migrate-run');
      await _press(tester, 'tom-migrate-retire');
      await _press(tester, 'tom-migrate-cancel');

      expect(source.retirements, 0);
      expect(
        find.byKey(const Key('tom-migrate-retire')),
        findsOneWidget,
        reason: 'still offered — declining is not abandoning',
      );
      controller.dispose();
    });

    testWidgets('warns when the pin did not reach the settings container', (
      tester,
    ) async {
      persistSucceeds = false;
      final controller = controllerFor();
      await controller.retain(_doc);
      await tester.pumpWidget(_host(controller));

      await _press(tester, 'tom-migrate-run');

      expect(find.textContaining('will not survive'), findsOneWidget);
      controller.dispose();
    });

    testWidgets('a local folder is told there is nothing to switch to', (
      tester,
    ) async {
      final controller = controllerFor();
      await controller.retain('/docs/handbook.webwork.kdbx');
      await tester.pumpWidget(
        _host(controller, documentLocator: '/docs/handbook.webwork.kdbx'),
      );

      expect(find.byKey(const Key('tom-migrate-run')), findsNothing);
      expect(find.textContaining('only backend'), findsOneWidget);
      controller.dispose();
    });
  });

  group('woneprpb21 reaching the action', () {
    // The panel is only an action if a user can get to it, and the Collaboration
    // area is the one surface in the shell that already enumerates **folders** —
    // which is the unit §5 switches. Anywhere else (a document menu, the status
    // line) would offer a per-document control for a per-folder act, and the
    // first two documents in one folder would disagree about what it did.
    testWidgets(
      'every open folder offers the switch from the Collaboration area',
      (tester) async {
        final controller = controllerFor();
        await controller.retain(_doc);
        final app = _appState(controller);
        await tester.pumpWidget(_collaborationHost(app));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('webwork-migrate-open|$_folder')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('webwork-migrate-open|$_folder')),
        );
        await tester.pumpAndSettle();

        // The same panel, not a second implementation of it.
        expect(find.byType(TomBackendMigrationPanel), findsOneWidget);
        expect(find.byKey(const Key('tom-migrate-run')), findsOneWidget);
        app.dispose();
      },
    );

    testWidgets('and it survives the migration it starts', (tester) async {
      // The dialog holds the panel, and `pendingMigration` lives on the
      // controller rather than in the panel's state precisely so that the report
      // is still there to read. Closing the dialog on completion would strand a
      // source nobody could retire.
      final controller = controllerFor();
      await controller.retain(_doc);
      await live(controller).addComment(_idIntro, _comment('c-1', 'first'));
      final app = _appState(controller);
      await tester.pumpWidget(_collaborationHost(app));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('webwork-migrate-open|$_folder')));
      await tester.pumpAndSettle();
      await _press(tester, 'tom-migrate-run');

      // Matched on the report's own sentence, not on "1 comment": the index
      // behind the dialog says "1 comment(s)" about the same annotation, and a
      // finder that could not tell them apart would pass on the wrong one.
      expect(find.textContaining('Copied to'), findsOneWidget);
      expect(find.textContaining('1 comment,'), findsOneWidget);
      expect(find.byKey(const Key('tom-migrate-retire')), findsOneWidget);
      app.dispose();
    });
  });
}

/// A shell state carrying [controller], for the Collaboration-area tests.
WebworkAppState _appState(TomAnnotationController controller) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
    annotations: controller,
  );
}

Widget _collaborationHost(WebworkAppState app) => MaterialApp(
  home: WebworkAppScope(
    state: app,
    child: const Scaffold(body: WebworkCollaborationPanel()),
  ),
);

Widget _host(
  TomAnnotationController controller, {
  String documentLocator = _doc,
}) => MaterialApp(
  home: Scaffold(
    body: webworkAnnotationUiScope().runInScope(
      () => TomBackendMigrationPanel(
        controller: controller,
        scope: webworkAnnotationScopeFor(documentLocator),
        heldAnchors: () => const {_idIntro, _idTasks},
      ),
    ),
  ),
);
