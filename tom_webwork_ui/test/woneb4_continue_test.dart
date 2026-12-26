/// 06_woneb4: continue where you left off (D4 §2.7, §4.3).
///
/// What these pin, through the running shell over one device — its state
/// store, its local copies — and a remote other devices share:
///
/// - C1: a restart brings back the area layout, every tab with its view mode,
///   scroll offset and selected block, the maximized part, and the unsaved
///   changes, after *Continue where you left off*;
/// - C2: a session that left nothing unsaved continues without asking;
/// - C3: *Start fresh* at the start asks to confirm, listing the documents;
///   confirmed, it discards their unsaved changes and shows the default
///   layout with nothing open; cancelled, it asks the first question again;
/// - C4: Start fresh as a command (`webwork.startFresh`): asks only when
///   unsaved changes would be discarded;
/// - C5: a tab of an encrypted document whose key is not held is locked; its
///   *Enter key* asks for the key and opens it;
/// - C6: an area the build no longer registers opens the first area;
/// - C7: a tab's body comes back scrolled where it was left, and a scroll is
///   recorded when it ends;
/// - C8: the start question's buttons are drawn as their grades say.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeMemoryStateStore;
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = 'mem:/w/handbook.webwork';
const vault = 'mem:/w/vault.webwork.kdbx';
const r0 = '0b4a0000-0000-4000-9000-000000000001';
const r1 = '0b4a0000-0000-4000-9000-000000000002';
const passphrase = 'woneb4 vault key';

WebworkDocument handbook() => WebworkDocument.of(
  rootId: r0,
  sections: [
    WebworkSection(
      id: r0,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: r1))],
    ),
    WebworkSection(
      id: r1,
      headline: 'Intro',
      type: WebworkBodyKind.richtext,
      content: const {'text': 'Hello.'},
    ),
  ],
);

/// One device: what it keeps between sessions.
class Device {
  Device(this.remote);

  final TomMemoryRemote remote;
  final ForgeMemoryStateStore store = ForgeMemoryStateStore();
  final TomBundleMedium copies = TomMemoryBundleMedium();

  WebworkAppState app() {
    final provider = TomKdbxKeyProvider();
    final keys = WebworkKeyController(
      provider: provider,
      store: TomInMemoryKeyStore(),
    );
    return WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(
        keys: keys,
        backends: [TomMemoryStorage(remote)],
        codecs: [
          const WebworkBundleDocumentCodec(),
          WebworkKdbxDocumentCodec(keys: provider),
        ],
        localCopiesMedium: copies,
      ),
      keys: keys,
    );
  }
}

/// A remote holding the handbook, and the vault under [passphrase].
Future<TomMemoryRemote> seeded() async {
  final remote = TomMemoryRemote();
  final provider = TomKdbxKeyProvider();
  final keys = WebworkKeyController(
    provider: provider,
    store: TomInMemoryKeyStore(),
  );
  final lifecycle = WebworkLifecycleController(
    keys: keys,
    backends: [TomMemoryStorage(remote)],
    codecs: [
      const WebworkBundleDocumentCodec(),
      WebworkKdbxDocumentCodec(keys: provider),
    ],
  );
  await lifecycle.save(
    WebworkOpenDocument(locator: locator, document: handbook()),
  );
  await keys.registerOverride(
    vault,
    const TomKeyMaterial(passphrase: passphrase),
  );
  await lifecycle.save(
    WebworkOpenDocument(locator: vault, document: handbook()),
  );
  return remote;
}

/// The shell over [app], with its navigator.
Future<void> pumpShell(WidgetTester tester, WebworkAppState app) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  await tester.pump();
}

/// Pumps and lets real asynchronous work run until [done] answers true.
Future<void> until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: 'it did not finish');
  await tester.pumpAndSettle();
}

/// Starts the restore, and answers whether it has finished.
bool Function() startRestore(WebworkAppState app, Device device) {
  var finished = false;
  unawaited(
    restoreWebworkWorkspace(
      app,
      store: device.store,
    ).whenComplete(() => finished = true),
  );
  return () => finished;
}

/// The first session: restored over [device], the handbook open with its
/// Intro tab in source view, scrolled and on a block, the middle panel
/// maximized, and (with [unsaved]) an edit left unsaved.
Future<void> firstSession(
  WidgetTester tester,
  Device device, {
  bool unsaved = true,
}) async {
  final app = device.app();
  addTearDown(app.dispose);
  await pumpShell(tester, app);
  final restored = startRestore(app, device);
  await until(tester, restored);
  final open = (await tester.runAsync(() => app.lifecycle.open(locator)))!;
  app.workspace.openDocument(open);
  final intro = app.tabs.openSection(locator: locator, sectionId: r1);
  app.tabs
    ..setViewMode(intro, WebworkViewMode.source)
    ..setPlace(intro, scroll: 140, selection: 'block-7');
  app.areaLayout.maximize(
    TomAreaMaximizable.middlePanel,
    TomAreaMaximizeMode.coverMiddle,
  );
  if (unsaved) {
    app.workspace.documents[locator]!.updateContent(r1, const {
      'text': 'Unsaved.',
    });
    await tester.runAsync(() => webworkKeepUnsavedOnDevice(app));
  }
  await tester.runAsync(() => app.areaLayout.flushed());
  // The app goes: killed, or quit.
  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('C1: a restart restores the layout, every tab\'s place and the '
      'unsaved changes, after Continue where you left off', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    await firstSession(tester, device);

    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    final restored = startRestore(app, device);
    await until(
      tester,
      () => find.byKey(const Key('webwork-continue')).evaluate().isNotEmpty,
    );
    expect(
      find.byKey(const ValueKey('webwork-continue-document-handbook')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('webwork-continue-continue')));
    await until(tester, restored);

    final document = app.workspace.documents[locator]!;
    expect(document.sections[r1]!.content['text'], 'Unsaved.');
    expect(document.dirty, isTrue);
    final intro = app.tabs.sectionTabs.singleWhere((t) => t.sectionId == r1);
    expect(intro.sectionId, r1);
    expect(intro.viewMode, WebworkViewMode.source);
    expect(intro.scroll, 140);
    expect(intro.selection, 'block-7');
    expect(app.areaLayout.maximized, TomAreaMaximizable.middlePanel);
    expect(app.areaLayout.activeArea.id, WebworkAreaIds.documents);
  });

  testWidgets('C2: a session that left nothing unsaved continues without '
      'asking', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    await firstSession(tester, device, unsaved: false);

    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    final restored = startRestore(app, device);
    await until(tester, restored);
    expect(find.byKey(const Key('webwork-continue')), findsNothing);
    expect(app.workspace.documents.keys, [locator]);
    expect(
      app.tabs.sectionTabs.singleWhere((t) => t.sectionId == r1).scroll,
      140,
    );
  });

  testWidgets('C3: Start fresh at the start confirms, discards and shows the '
      'default layout; cancelling asks again', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    await firstSession(tester, device);

    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    final restored = startRestore(app, device);
    await until(
      tester,
      () => find.byKey(const Key('webwork-continue')).evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('webwork-continue-start-fresh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-start-fresh')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('webwork-continue-document-handbook')),
      findsOneWidget,
    );
    // Cancelled: the first question again.
    await tester.tap(find.byKey(const Key('webwork-start-fresh-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-continue')), findsOneWidget);

    await tester.tap(find.byKey(const Key('webwork-continue-start-fresh')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('webwork-start-fresh-discard')));
    await until(tester, restored);

    expect(app.workspace.documents, isEmpty);
    expect(app.areaLayout.editors, isEmpty);
    expect(app.areaLayout.maximized, isNull);
    expect(
      await tester.runAsync(() => app.lifecycle.localCopies!.locators()),
      isEmpty,
    );
    // Storage still holds what was saved; only the unsaved work went.
    final stored = (await tester.runAsync(() => app.lifecycle.open(locator)))!;
    expect(stored.document.sections[r1]!.content['text'], 'Hello.');
  });

  testWidgets('C4: Start fresh as a command asks only when unsaved changes '
      'would be discarded', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    await until(tester, startRestore(app, device));
    expect(
      webworkFrameActions(app).map((a) => a.id),
      contains('webwork.startFresh'),
    );
    final open = (await tester.runAsync(() => app.lifecycle.open(locator)))!;
    app.workspace.openDocument(open);
    app.tabs.openSection(locator: locator, sectionId: r1);
    await tester.pumpAndSettle();

    // Clean: no question, everything closes.
    var done = false;
    unawaited(
      runWebworkStartFresh(app.flowContext!()!).then((went) => done = went),
    );
    await until(tester, () => done);
    expect(find.byKey(const Key('webwork-start-fresh')), findsNothing);
    expect(app.workspace.documents, isEmpty);
    expect(app.areaLayout.editors, isEmpty);

    // Unsaved: asked, and discarded on confirmation.
    app.workspace.openDocument(
      (await tester.runAsync(() => app.lifecycle.open(locator)))!,
    );
    app.workspace.documents[locator]!.updateContent(r1, const {'text': 'X'});
    await tester.runAsync(() => app.autosave!.writeNow(locator));
    await tester.pumpAndSettle();
    done = false;
    unawaited(
      runWebworkStartFresh(app.flowContext!()!).then((went) => done = went),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-start-fresh')), findsOneWidget);
    await tester.tap(find.byKey(const Key('webwork-start-fresh-discard')));
    await until(tester, () => done);
    expect(app.workspace.documents, isEmpty);
    expect(
      await tester.runAsync(() => app.lifecycle.localCopies!.has(locator)),
      isFalse,
    );
  });

  testWidgets('C5: a tab of an encrypted document whose key is not held is '
      'locked until its key is entered', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    await device.store.write('workspaceLayout', {
      'area': WebworkAreaIds.documents,
      'areas': {
        WebworkAreaIds.documents: {
          'panes': [
            {
              'weight': 1,
              'active': 0,
              'editors': [
                webworkTabUri(WebworkTab(documentLocator: vault, sectionId: r1))
                    .toString(),
              ],
            },
          ],
          'activePane': 0,
          'state': {
            'documents': [vault],
          },
        },
      },
    });
    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    await until(tester, startRestore(app, device));

    final placeholder = app.tabs.activeEditor;
    expect(placeholder, isA<WebworkPlaceholderEditor>());
    expect((placeholder! as WebworkPlaceholderEditor).locked, isTrue);
    expect(placeholder.icon, Icons.lock_outline);
    expect(find.text('"vault.webwork.kdbx" is locked.'), findsOneWidget);
    expect(
      find.byKey(const Key('tom-key-passphrase')),
      findsNothing,
      reason: 'a restore never prompts',
    );

    await tester.tap(find.byKey(const Key('webwork-placeholder-unlock')));
    await until(
      tester,
      () => find.byKey(const Key('tom-key-passphrase')).evaluate().isNotEmpty,
    );
    await tester.enterText(
      find.byKey(const Key('tom-key-passphrase')),
      passphrase,
    );
    await tester.tap(find.byKey(const Key('tom-key-confirm')));
    await until(tester, () => app.workspace.documents.containsKey(vault));
    expect(app.tabs.activeEditor, isA<WebworkTabEditor>());
    expect(app.tabs.activeTab?.sectionId, r1);
    expect(app.tabs.lockedDocuments, isEmpty);
  });

  testWidgets('C6: an area the build no longer registers opens the first '
      'area', (tester) async {
    final remote = (await tester.runAsync(seeded))!;
    final device = Device(remote);
    await device.store.write('workspaceLayout', {
      'area': 'retired-area',
      'areas': {'retired-area': <String, Object?>{}},
    });
    final app = device.app();
    addTearDown(app.dispose);
    await pumpShell(tester, app);
    await until(tester, startRestore(app, device));
    expect(app.areaLayout.activeArea.id, app.areaLayout.areas.first.id);
  });

  testWidgets('C7: a tab\'s body comes back scrolled where it was left; a '
      'scroll is recorded when it ends', (tester) async {
    final app = Device(TomMemoryRemote()).app();
    addTearDown(app.dispose);
    final tab = WebworkTab(documentLocator: locator, sectionId: r1)
      ..scroll = 300;
    await tester.pumpWidget(
      MaterialApp(
        home: WebworkAppScope(
          state: app,
          child: Scaffold(
            body: WebworkTabScrollKeeper(
              tab: tab,
              child: ListView(
                children: [
                  for (var i = 0; i < 100; i++)
                    SizedBox(height: 40, child: Text('row $i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.pixels, 300);

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tab.scroll, closeTo(500, 1));
  });

  testWidgets('C8: the start question\'s buttons are drawn as their grades '
      'say', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.continue.startFreshButton': TomAuthState.none,
        'tom_webwork_ui.continue.continueButton': TomAuthState.disabled,
      },
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWebworkContinueDialog(
                  context,
                  documents: const ['handbook'],
                ),
                child: const Text('ask'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('webwork-continue-start-fresh')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('webwork-continue-continue')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('webwork-continue-continue')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('webwork-continue')),
          findsOneWidget,
          reason: 'disabled: the question stays',
        );
      },
    );
  });
}
