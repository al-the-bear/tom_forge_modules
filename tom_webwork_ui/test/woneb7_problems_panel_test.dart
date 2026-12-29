/// 06_woneb7: the bottom panel's Problems (D4 §2.11).
///
/// - Q1: an open document's own findings — a missing reference, a formula
///   error — are listed, counted in the badge, and leave with their causes
///   and with the document;
/// - Q2: a sync conflict is a problem while it lasts;
/// - Q3: an undelivered annotation and one on a block that is gone;
/// - Q4: a script's last run and its analyzer diagnostics;
/// - Q5: a todo file's findings while its tab is open;
/// - Q6: the tab is Forge's Problems view: it groups by document and source,
///   a burst starts folded, each area filters by severity and source in its
///   own filter, a row names its place and jumps to its cell's section;
/// - Q6b: one view per area over the mirror, a todo file's finding with its
///   todo, nothing opened for a diagnostic not of the mirror;
/// - Q7: the tab's command shows it and hides it again;
/// - Q8: the tab and the view's chips are drawn as their grades say.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show DiagnosticCategory, ForgeDiagnostic, ForgeSeverity, ForgeTextRange;
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = '/docs/handbook.webwork';
const idRoot = '0b7a0000-0000-4000-9000-000000000001';
const idText = '0b7a0000-0000-4000-9000-000000000002';
const idSheet = '0b7a0000-0000-4000-9000-000000000003';
const idScript = '0b7a0000-0000-4000-9000-000000000004';
const idGone = '0b7a0000-0000-4000-9000-0000000000ff';
const me = 'gh-me';

final class MemoryStore extends TomAnnotationStoreBase {
  MemoryStore(this.scope);

  @override
  final TomAnnotationScope scope;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retryUndelivered() async => offlineFailures.clear();

  @override
  Future<void> retireSource() async {}
}

/// A script host whose every run fails at line 3.
class FailingScriptHost implements WebworkScriptHost {
  @override
  bool get isAvailable => true;

  @override
  Future<WebworkScriptResult> run(WebworkScriptRun run) async =>
      WebworkScriptResult(
        record: ScriptRunRecord.fromResolution(
          webworkResolveScriptPermissions(
            profile: ScriptProfile.full,
            settings: ScriptingPermissionSet.empty,
            document: ScriptingPermissionSet.empty,
          ),
          runId: 'run-1',
          startedAt: DateTime.now().toUtc(),
          sourceHash: 'hash',
          status: ScriptRunStatus.failed,
          elapsed: const Duration(milliseconds: 7),
        ),
        error: WebworkScriptError(
          'boom',
          kind: 'runtime',
          frames: const [WebworkScriptFrame(line: 3)],
        ),
      );

  @override
  Future<WebworkScriptAnalysis> analyze(WebworkScriptSource source) async =>
      WebworkScriptAnalysis.clean;
}

WebworkDocument handbook({List<WebworkRef> extra = const []}) =>
    WebworkDocument.of(
      rootId: idRoot,
      sections: [
        WebworkSection(
          id: idRoot,
          headline: 'Handbook',
          type: WebworkBodyKind.container,
          children: [
            const WebworkChild(ref: WebworkRef(sectionId: idText)),
            const WebworkChild(ref: WebworkRef(sectionId: idSheet)),
            const WebworkChild(ref: WebworkRef(sectionId: idScript)),
            for (final ref in extra) WebworkChild(ref: ref),
          ],
        ),
        WebworkSection(
          id: idText,
          headline: 'Chapter 1',
          type: WebworkBodyKind.richtext,
          content: const {'text': 'body'},
        ),
        WebworkSection(
          id: idSheet,
          headline: 'Budget',
          type: WebworkBodyKind.spreadsheet,
          content: const {
            'columns': [],
            'cells': {
              'A1': {'value': 0},
              'B1': {'formula': '=1/A1'},
            },
          },
        ),
        WebworkSection(
          id: idScript,
          headline: 'Report script',
          type: WebworkBodyKind.script,
          content: const {'language': 'dart', 'source': 'void main() {}'},
        ),
      ],
    );

({WebworkAppState app, MemoryStore store}) harness({
  WebworkDocument? document,
}) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  late MemoryStore store;
  final controller = TomAnnotationController(
    scopeFor: webworkAnnotationScopeFor,
    settings: TomCollaborationSettings(),
    identity: TomIdentity(authorId: me, displayName: 'Me'),
    createStore: (scope, backend, form) =>
        TomAnnotationStoreResult(store = MemoryStore(scope)),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
    annotations: controller,
    scripts: WebworkScriptController(host: FailingScriptHost()),
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: document ?? handbook()),
    reveal: false,
  );
  // The annotation store of the document's folder.
  app.annotationsFor(locator);
  return (app: app, store: store);
}

Future<void> pumpShell(WidgetTester tester, WebworkAppState app) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  await tester.runAsync(() => app.areaLayout.restore());
  await tester.pumpAndSettle();
}

/// The key of Forge's group header for [uri], or for [source] under it.
Key groupKey(Uri uri, [String? source]) => ValueKey(
  source == null
      ? 'forge.problems.group.$uri'
      : 'forge.problems.group.$uri.$source',
);

List<WebworkProblem> of(WebworkAppState app, WebworkProblemSource source) => [
  for (final problem in app.problems.all)
    if (problem.source == source) problem,
];

void main() {
  testWidgets('Q1: a document\'s own findings, the badge, and their going', (
    tester,
  ) async {
    final h = harness(
      document: handbook(extra: const [WebworkRef(sectionId: idGone)]),
    );
    await pumpShell(tester, h.app);
    final app = h.app;
    await tester.pump();

    expect(of(app, WebworkProblemSource.references), hasLength(1));
    expect(of(app, WebworkProblemSource.formulas).single.anchor.cell, 'B1');
    expect(app.problemCount.value, app.problems.errorsAndWarnings);
    expect(app.problemCount.value, greaterThanOrEqualTo(2));

    // The cause mended: the slot removed, the cell fixed.
    final document = app.workspace.documents[locator]!;
    document.removeChild(idRoot, 3);
    webworkWriteContent(document.sections[idSheet]!, {
      'columns': const [],
      'cells': {
        'A1': {'value': 2},
        'B1': {'formula': '=1/A1'},
      },
    });
    await tester.pump();
    expect(of(app, WebworkProblemSource.references), isEmpty);
    expect(of(app, WebworkProblemSource.formulas), isEmpty);

    // The document closed: its findings leave.
    app.workspace.closeDocument(locator);
    await tester.pump();
    expect(app.problems.owners, isNot(contains(locator)));
  });

  testWidgets('Q2: a sync conflict while it lasts', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final app = h.app;
    app.sync.recordConflicts(locator, [
      TomMergeConflict<WebworkSection>(
        key: idText,
        base: null,
        ours: WebworkSection(
          id: idText,
          headline: 'Chapter 1',
          type: WebworkBodyKind.richtext,
        ),
        theirs: WebworkSection(
          id: idText,
          headline: 'Chapter one',
          type: WebworkBodyKind.richtext,
        ),
        chosen: WebworkSection(
          id: idText,
          headline: 'Chapter one',
          type: WebworkBodyKind.richtext,
        ),
      ),
    ]);
    await tester.pump();
    expect(
      of(app, WebworkProblemSource.sync).single.severity,
      WebworkProblemSeverity.error,
    );
    await tester.runAsync(() => app.sync.untrack(locator));
    await tester.pump();
    expect(of(app, WebworkProblemSource.sync), isEmpty);
  });

  testWidgets('Q3: undelivered annotations and one on a block that is gone', (
    tester,
  ) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final app = h.app;
    final store = h.store;

    store.offlineFailures[idText] = StateError('offline');
    app.annotations!.notifyListeners();
    expect(of(app, WebworkProblemSource.annotations), hasLength(1));

    await tester.runAsync(() => store.retryUndelivered());
    await tester.runAsync(
      () => store.addComment(
        idText,
        TomComment(
          id: 'c1',
          created: DateTime.utc(2026, 12, 26),
          author: me,
          body: 'On a gone block',
          blockId: 'gone-block',
        ),
      ),
    );
    app.annotations!.notifyListeners();
    final lost = of(app, WebworkProblemSource.annotations).single;
    expect(lost.anchor.sectionId, idText);
    expect(lost.headline, 'Chapter 1');
  });

  testWidgets('Q4: a script\'s last run and its analyzer diagnostics', (
    tester,
  ) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final app = h.app;
    final document = app.workspace.documents[locator]!;
    await tester.runAsync(
      () => app.scripts.run(
        document: document,
        locator: locator,
        section: document.sections[idScript]!,
      ),
    );
    await tester.pump();
    final run = of(app, WebworkProblemSource.scripts).single;
    expect(run.severity, WebworkProblemSeverity.error);
    expect(run.anchor.line, 3);

    app.reportScriptProblems(const WebworkSectionTarget(locator, idScript), [
      (
        line: 1,
        column: 6,
        message: 'Unused import',
        severity: WebworkProblemSeverity.warning,
      ),
    ]);
    expect(of(app, WebworkProblemSource.scripts), hasLength(2));
  });

  testWidgets('Q5: a todo file\'s findings while its tab is open', (
    tester,
  ) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final app = h.app;
    const root = '/work';
    app.tabs.openFile(root: root, path: 'todos.todo.yaml');
    await tester.pump();
    final tab = app.tabs.panes
        .expand((p) => p.tabs)
        .whereType<WebworkFileTab>()
        .single;
    app.problemSources.reportTodoFile(tab, '/work/todos.todo.yaml', [
      (message: 'todo 1/status: not allowed', todoId: 't1', title: 'Water'),
    ]);
    final found = of(app, WebworkProblemSource.todoFiles).single;
    expect(found.anchor.todoFile, '/work/todos.todo.yaml');
    expect(found.anchor.todoId, 't1');

    await tester.runAsync(() => app.tabs.close(tab));
    await tester.pump();
    expect(of(app, WebworkProblemSource.todoFiles), isEmpty);
  });

  testWidgets('Q6: grouping, bursts, per-area filters, jumps', (tester) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final app = h.app;
    // A burst: 25 broken references in one document.
    app.problems.set('/docs/burst.webwork', WebworkProblemSource.references, [
      for (var i = 0; i < 25; i++)
        WebworkProblem(
          source: WebworkProblemSource.references,
          severity: WebworkProblemSeverity.error,
          message: ForgeText.literal('Broken $i'),
          anchor: const WebworkProblemAnchor(
            documentLocator: '/docs/burst.webwork',
          ),
        ),
    ]);
    app.areaLayout.toggleBottomTab(webworkProblemsTabId);
    await tester.pumpAndSettle();

    // Forge's view, grouped by the document's name and then the source's.
    final handbookUri = webworkProblemOwnerUri(locator);
    expect(find.byKey(groupKey(handbookUri)), findsOneWidget);
    expect(find.text('handbook'), findsWidgets);
    expect(find.byKey(groupKey(handbookUri, 'Formulas')), findsOneWidget);
    // A row names where it is: the section's headline and the cell.
    expect(find.text('Budget · Cell B1'), findsOneWidget);

    // The burst starts folded, its document and its source alike; opening
    // them shows its rows.
    final burstUri = webworkProblemOwnerUri('/docs/burst.webwork');
    final burst = groupKey(burstUri, 'References');
    expect(find.byKey(groupKey(burstUri)), findsOneWidget);
    expect(find.byKey(burst), findsNothing);
    expect(find.text('Broken 0'), findsNothing);
    await tester.ensureVisible(find.byKey(groupKey(burstUri)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(groupKey(burstUri)));
    await tester.pumpAndSettle();
    expect(find.text('Broken 0'), findsNothing);
    await tester.ensureVisible(find.byKey(burst));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(burst));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Broken 0'),
      40,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Broken 0'), findsOneWidget);

    // The area's filter: references hidden; another area's is its own. The
    // chips scroll sideways in the view's tool bar.
    final references = find.byKey(
      const ValueKey('forge.problems.source.References'),
    );
    await tester.ensureVisible(references);
    await tester.pumpAndSettle();
    await tester.tap(references);
    await tester.pumpAndSettle();
    expect(find.byKey(burst), findsNothing);
    expect(app.problemFilterOf(WebworkAreaIds.documents).value.hiddenSources, {
      'References',
    });
    expect(app.problemFilterOf('scripting').value, const ForgeProblemsFilter());

    // A row jumps to its cell's section.
    await tester.ensureVisible(find.text('Budget · Cell B1'));
    await tester.tap(find.text('Budget · Cell B1'));
    await tester.pumpAndSettle();
    expect(app.tabs.activeTab?.sectionId, idSheet);

    // Information only: the formula's error leaves the list.
    final infos = find.byKey(const ValueKey('forge.problems.severity.infos'));
    await tester.ensureVisible(infos);
    await tester.pumpAndSettle();
    await tester.tap(infos);
    await tester.pumpAndSettle();
    expect(find.text('Budget · Cell B1'), findsNothing);
    expect(
      app.problemFilterOf(WebworkAreaIds.documents).value.severity,
      ForgeProblemsSeverity.infos,
    );
  });

  test('Q6b: the view opens a todo file\'s finding, and none of another '
      'mirror', () async {
    final h = harness();
    addTearDown(h.app.dispose);
    final app = h.app;
    final view = app.problemsViewOf(WebworkAreaIds.documents);
    expect(app.problemsViewOf(WebworkAreaIds.documents), same(view));
    expect(view.filter, same(app.problemFilterOf(WebworkAreaIds.documents)));
    expect(view.collapseThreshold, webworkProblemsBurst);
    app.problems.set('/work/todos.todo.yaml', WebworkProblemSource.todoFiles, [
      const WebworkProblem(
        source: WebworkProblemSource.todoFiles,
        severity: WebworkProblemSeverity.warning,
        message: ForgeText.literal('Unknown status'),
        anchor: WebworkProblemAnchor(
          todoFile: '/work/todos.todo.yaml',
          todoId: 't1',
        ),
      ),
    ]);
    await pumpEventQueue();
    final mirror = app.problemDiagnostics;
    final uri = webworkProblemOwnerUri('/work/todos.todo.yaml');
    expect(mirror.ownerOf(uri), '/work/todos.todo.yaml');
    expect(view.groupName(uri), 'todos.todo.yaml');
    final diagnostic = app.problemDiagnosticManager.forUri(uri).single;
    expect(diagnostic.source, 'Todo files');
    expect(diagnostic.category, DiagnosticCategory.analysis);
    expect(mirror.problemOf(diagnostic)?.anchor.todoId, 't1');
    expect(view.positionOf(diagnostic), isNull, reason: 'no headline or line');
    // Not one of the mirror's: nothing to open.
    final foreign = ForgeDiagnostic(
      uri: uri,
      range: const ForgeTextRange.empty(),
      message: 'Unknown status',
      severity: ForgeSeverity.warning,
      source: 'Todo files',
    );
    expect(mirror.problemOf(foreign), isNull);
    view.onOpen!(foreign);
  });

  testWidgets('Q7: the tab\'s command shows it and hides it again', (
    tester,
  ) async {
    final h = harness();
    await pumpShell(tester, h.app);
    final layout = h.app.areaLayout;
    final action = webworkFrameActions(h.app)
        .singleWhere((a) => a.id == 'webwork.toggleProblems');
    final context = tester.element(find.byType(WebworkShell));
    action.run(context, h.app);
    expect(layout.isBottomShown, isTrue);
    expect(layout.bottomTabId, webworkProblemsTabId);
    action.run(context, h.app);
    expect(layout.isBottomShown, isFalse);
    expect(action.shortcut, isNotNull);
  });

  testWidgets('Q8: the tab and its chips follow their grades', (tester) async {
    await withAuthGrades(
      {
        'tom_forge_problems_view.views.problemsView.sourceFilterChip':
            TomAuthState.none,
        'tom_forge_problems_view.views.problemsView.errorsFilterChip':
            TomAuthState.disabled,
      },
      () async {
        final h = harness();
        await pumpShell(tester, h.app);
        h.app.areaLayout.toggleBottomTab(webworkProblemsTabId);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('forge.problems.source.Formulas')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const ValueKey('forge.problems.severity.errors')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(
          h.app.problemFilterOf(WebworkAreaIds.documents).value.severity,
          ForgeProblemsSeverity.all,
        );
      },
    );
    await withAuthGrades(
      {'tom_webwork_ui.bottomPanel': TomAuthState.none},
      () async {
        final h = harness();
        await pumpShell(tester, h.app);
        h.app.areaLayout.toggleBottomTab(webworkProblemsTabId);
        await tester.pumpAndSettle();
        expect(
          find.byKey(TomAreaLayout.bottomTabKey(webworkProblemsTabId)),
          findsNothing,
        );
      },
    );
  });
}
