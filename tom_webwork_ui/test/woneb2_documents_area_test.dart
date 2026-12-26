/// 07_woneb2 — the Documents area (D4 §2.1, §6.1, §6.3) and the quick-start
/// documents.
///
/// - A1: Documents' left tabs are Explorer, Outline, Categories, Search,
///   Workspace (only where a root registered the browser: not on web) and
///   Links; the Explorer no longer carries the TOC, the Outline tab is it;
/// - A2: New offers an empty document and a document with one text, mindmap
///   or spreadsheet section, which opens straight in that section;
/// - A3: the empty state offers New, Open, Register a location and the
///   documents opened recently, which open again;
/// - A4: the recent list is kept newest first, capped, persisted where a root
///   keeps it;
/// - A5: graded none, the empty state's buttons and the create dialog's
///   *Start with* are not offered.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _first = 'mem:/w/a/first.webwork';

/// A host with places: New writes where the test says, Open opens one,
/// Register a location keeps what it picks.
class _Actions
    implements
        WebworkShellActions,
        WebworkLocationPicker,
        WebworkLocationBrowser {
  _Actions(this.target);

  String target;
  var _ids = 0;
  final registered = <TomStorageLocation>[];

  // Distinct in their first eight characters, as UUIDs are: a bundle names
  // a part by its headline and the id's first eight.
  String _newId() =>
      '${(++_ids).toString().padLeft(8, '0')}-0000-4000-9000-0000000b5200';

  @override
  Future<void> newDocument(BuildContext context) => runWebworkCreate(
    context,
    pickLocator: (_, _) async => target,
    newId: _newId,
  );

  @override
  Future<void> openDocument(BuildContext context) =>
      runWebworkOpen(context, pickLocator: (_) async => target);

  @override
  Future<TomStorageLocation?> pickLocation(BuildContext context) async =>
      TomStorageLocation(locator: 'mem:/w/b/', displayName: 'Notes');

  @override
  Future<bool> registerLocation(TomStorageLocation location) async {
    registered.add(location);
    return true;
  }

  @override
  List<TomStorageLocation> get registeredLocations => registered;

  @override
  Future<void> openFrom(BuildContext context, String locator) async {}

  @override
  Future<bool> forgetLocation(BuildContext context, String locator) async =>
      false;

  @override
  Future<void> saveDocumentAs(BuildContext context, {String? locator}) async {}

  @override
  Future<void> importICalendar(BuildContext context) async {}

  @override
  Future<void> exportICalendar(BuildContext context) async {}

  @override
  Future<void> printSection(BuildContext context, {String? sectionId}) async {}

  @override
  Future<void> copyWithFormatting(
    BuildContext context, {
    String? sectionId,
  }) async {}
}

WebworkAppState _app(TomMemoryRemote remote) {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(remote)],
    ),
    keys: keys,
  );
}

Future<(WebworkAppState, _Actions)> _shell(
  WidgetTester tester, {
  TomMemoryRemote? remote,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = _app(remote ?? TomMemoryRemote());
  addTearDown(app.dispose);
  final actions = _Actions(_first);
  app.actions = actions;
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
  return (app, actions);
}

/// Creates a document through the empty state's New, starting with [start].
Future<void> _create(
  WidgetTester tester,
  WebworkAppState app,
  WebworkQuickStart start,
) async {
  await tester.tap(find.byKey(WebworkWelcomePane.newKey));
  await tester.pumpAndSettle();
  expect(find.text('Start with'), findsOneWidget);
  await tester.tap(find.byKey(Key('webwork-create-start-${start.name}')));
  await tester.tap(find.byKey(const Key('webwork-create-location')));
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const Key('webwork-create-confirm')));
    for (var i = 0; i < 20 && app.workspace.openDocuments.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('A1: Documents\' left tabs; the Outline tab is the TOC, the '
      'Explorer has none [1226]', (tester) async {
    final (app, _) = await _shell(tester);
    final documents = app.areaLayout.areaById(WebworkAreaIds.documents)!;
    expect(
      [
        for (final tab in documents.leftTabs)
          if (tab.available?.call() ?? true) tab.id,
      ],
      [
        WebworkAreaIds.explorerTab,
        WebworkAreaIds.outlineTab,
        WebworkAreaIds.categoriesTab,
        WebworkAreaIds.searchTab,
        // No Workspace browser registered (the web root registers none).
        WebworkAreaIds.linksTab,
        WebworkAreaIds.boardsTab,
        WebworkAreaIds.collaborationTab,
      ],
    );
    expect(find.byKey(const Key('webwork-explorer-toc-toggle')), findsNothing);

    webworkShowDocumentsTab(app, WebworkAreaIds.outlineTab);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No active document: open a section to see its document\'s outline.',
      ),
      findsOneWidget,
    );
  });

  for (final (start, type) in [
    (WebworkQuickStart.text, WebworkBodyKind.richtext),
    (WebworkQuickStart.spreadsheet, WebworkBodyKind.spreadsheet),
    (WebworkQuickStart.mindmap, WebworkBodyKind.mindmap),
  ]) {
    testWidgets('A2: a quick-start ${start.name} document opens in its one '
        'section [1226]', (tester) async {
      final (app, _) = await _shell(tester);
      await _create(tester, app, start);
      final document = app.workspace.documents[_first]!;
      final root = document.sections[document.rootId]!;
      expect(root.children, hasLength(1));
      final section = document.sections[root.children.single.ref.sectionId]!;
      expect(section.type, type);
      expect(section.headline, 'Untitled');
      expect(app.tabs.activeTab?.sectionId, section.id);
      expect(
        [for (final t in app.tabs.sectionTabs) t.sectionId],
        [section.id],
        reason: 'the section alone, not the root beside it',
      );
      expect(
        app.workspace.isDirty(_first),
        isFalse,
        reason: 'its initial state',
      );
    });
  }

  testWidgets('A2b: an empty document opens at its root [1226]', (
    tester,
  ) async {
    final (app, _) = await _shell(tester);
    await _create(tester, app, WebworkQuickStart.empty);
    final document = app.workspace.documents[_first]!;
    expect(document.sections, hasLength(1));
    expect(app.tabs.activeTab?.sectionId, document.rootId);
  });

  testWidgets('A3: the empty state — New, Open, Register a location, the '
      'recent documents [1226]', (tester) async {
    final remote = TomMemoryRemote();
    final (app, actions) = await _shell(tester, remote: remote);
    expect(find.byKey(WebworkWelcomePane.newKey), findsOneWidget);
    expect(find.byKey(WebworkWelcomePane.openKey), findsOneWidget);
    expect(find.text('Recent documents'), findsNothing);

    await tester.tap(find.byKey(WebworkWelcomePane.registerKey));
    await tester.pumpAndSettle();
    expect(actions.registered.single.locator, 'mem:/w/b/');

    // A document created, closed: it is a recent one, opened again from
    // the list.
    await _create(tester, app, WebworkQuickStart.text);
    expect(app.recentDocuments.locators, [_first]);
    app.tabs.remove(app.tabs.activeTab!);
    app.workspace.closeDocument(_first);
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkWelcomePane.recentKey(_first)), findsOneWidget);
    expect(find.text('first'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(WebworkWelcomePane.recentKey(_first)));
      for (var i = 0; i < 20 && app.workspace.openDocuments.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(app.workspace.openDocuments.keys, [_first]);
  });

  test('A4: the recent list — newest first, capped, persisted [1226]', () {
    final recent = WebworkRecentDocuments();
    addTearDown(recent.dispose);
    final written = <List<String>>[];
    recent
      ..adopt(['b', 'a'])
      ..persist = (locators) async {
        written.add(locators);
        return true;
      };
    expect(written, isEmpty, reason: 'adopting writes nothing');
    recent.record('a');
    expect(recent.locators, ['a', 'b']);
    for (var i = 0; i < 12; i++) {
      recent.record('d$i');
    }
    expect(recent.locators, hasLength(WebworkDeviceKeys.recentDocumentsLimit));
    expect(recent.locators.first, 'd11');
    recent.forget('d11');
    expect(recent.locators.first, 'd10');
    expect(written.last, recent.locators);

    final device = TomDeviceSettings(
      locator: 'mem:/device.webwork.yaml',
      storage: TomMemoryStorage(TomMemoryRemote()),
    );
    device.recentDocuments = ['x', 'y'];
    expect(device.recentDocuments, ['x', 'y']);
    device.recentDocuments = const [];
    expect(device.recentDocuments, isEmpty);
  });

  testWidgets('A5: graded none, the empty state\'s buttons and Start with '
      'are not offered [1226]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.areas.documents.welcome.registerLocationButton':
            TomAuthState.none,
        'tom_webwork_ui.areas.documents.welcome.openButton': TomAuthState.none,
        'tom_webwork_ui.create.startSelect': TomAuthState.none,
      },
      () async {
        final (app, _) = await _shell(tester);
        expect(find.byKey(WebworkWelcomePane.registerKey), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(WebworkWelcomePane.openKey),
            matching: find.byType(FilledButton),
          ),
          findsNothing,
        );
        await tester.tap(find.byKey(WebworkWelcomePane.newKey));
        await tester.pumpAndSettle();
        expect(find.text('Start with'), findsNothing);
        expect(app.workspace.openDocuments, isEmpty);
      },
    );
  });
}
