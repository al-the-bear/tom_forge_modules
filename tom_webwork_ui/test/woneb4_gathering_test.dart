/// 07_woneb4 — what the item areas gather (D4 §2.1, DPAREAS-6; D3 §1.1
/// `areaGathering`).
///
/// - G1: the device key, the device index (headlines and todo fields, never
///   a password section's content, an encrypted document in memory only) and
///   its read-only store in the item index;
/// - G2: the loaded stores by default — the open documents and the registered
///   locations' todo files; the area says which documents it does not show;
/// - G3: every document: the background reading fills the device index, its
///   items show, opening one loads its document;
/// - G4: a locked KDBX document is said and read once unlocked;
/// - G5: the reading does not hold the UI;
/// - G6: Configuration's setting is kept in the device file, its state line
///   shows the index's size;
/// - G7: graded none, the notice's button and opening an item are refused.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'woneb17_typed_settings_test.dart' as w17;

const _place = 'mem:/w/g/';
const _open = '${_place}open.webwork';
const _closed = '${_place}closed.webwork';
const _secret = '${_place}secret.webwork.kdbx';
const _todos = '${_place}tasks.todo.yaml';

Credentials get _key => Credentials(ProtectedValue.fromString('woneb4'));

/// The memory backend with folders: a locator ending in `/` lists the
/// containers below it, one level at a time; [hold] keeps a listing waiting.
class _FolderStorage extends TomMemoryStorage {
  _FolderStorage(super.remote);

  final Set<String> containers = {};
  Completer<void>? hold;

  @override
  Future<String> commit(
    String locator,
    TomChangeset changeset, {
    String? expectedHead,
    String? message,
    void Function(TomCommitProgress progress)? onProgress,
  }) async {
    final head = await super.commit(
      locator,
      changeset,
      expectedHead: expectedHead,
      message: message,
      onProgress: onProgress,
    );
    containers.add(locator);
    return head;
  }

  @override
  Future<List<TomStorageEntry>> list(String locator) async {
    if (!locator.endsWith('/')) return super.list(locator);
    await hold?.future;
    final seen = <String, TomStorageEntry>{};
    for (final container in containers) {
      if (!container.startsWith(locator)) continue;
      final rest = container.substring(locator.length);
      final cut = rest.indexOf('/');
      final name = cut < 0 ? rest : '${rest.substring(0, cut)}/';
      final isFile =
          cut < 0 && !name.endsWith('.webwork') && !name.endsWith('.kdbx');
      seen[name] = TomStorageEntry(
        name: name,
        path: name,
        kind: isFile ? TomEntryKind.file : TomEntryKind.directory,
      );
    }
    return seen.values.toList();
  }
}

class _Actions implements WebworkShellActions, WebworkLocationBrowser {
  final registered = <TomStorageLocation>[
    const TomStorageLocation(locator: _place, displayName: 'Notes'),
  ];

  @override
  List<TomStorageLocation> get registeredLocations => registered;

  @override
  Future<bool> registerLocation(TomStorageLocation location) async {
    registered.add(location);
    return true;
  }

  @override
  Future<void> openFrom(BuildContext context, String locator) async {}

  @override
  Future<bool> forgetLocation(BuildContext context, String locator) async =>
      false;

  @override
  Future<void> newDocument(BuildContext context) async {}

  @override
  Future<void> openDocument(BuildContext context) async {}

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

TomItem _todo(String id, String title) =>
    TomItem.fromMap({'id': id, 'title': title, 'status': 'not-started'});

/// A document with a list of two todos (ids differing in their first eight
/// characters, as UUIDs do: a bundle names its parts by them).
WebworkDocument _document(
  String n,
  String title, {
  List<WebworkSection> more = const [],
}) => WebworkDocument.of(
  rootId: '${n}0000001-0000-4000-9000-0000000b5400',
  sections: [
    WebworkSection(
      id: '${n}0000001-0000-4000-9000-0000000b5400',
      headline: title,
      type: WebworkBodyKind.container,
      children: [WebworkChild.slot('${n}0000002-0000-4000-9000-0000000b5400')],
    ),
    WebworkSection(
      id: '${n}0000002-0000-4000-9000-0000000b5400',
      headline: '$title list',
      type: WebworkBodyKind.list,
      children: [
        WebworkChild.inline(_todo('${n}a', '$title first')),
        WebworkChild.inline(_todo('${n}b', '$title second')),
      ],
    ),
    ...more,
  ],
);

class _World {
  _World(this.app, this.storage, this.actions, this.provider);

  final TomKdbxKeyProvider provider;

  final WebworkAppState app;
  final _FolderStorage storage;
  final _Actions actions;
  final persisted = <Map<String, WebworkGatheringMode>>[];
}

Future<_World> _world(WidgetTester tester, {bool withSecret = false}) async {
  final storage = _FolderStorage(TomMemoryRemote());
  final provider = TomKdbxKeyProvider();
  final keys = WebworkKeyController(
    provider: provider,
    store: TomInMemoryKeyStore(),
  );
  final codecs = [
    const WebworkBundleDocumentCodec(),
    WebworkKdbxDocumentCodec(keys: provider),
  ];
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [storage],
      codecs: codecs,
    ),
    keys: keys,
  );
  final actions = _Actions();
  app.actions = actions;
  final world = _World(app, storage, actions, provider);
  app.gathering.persistModes = (modes) async {
    world.persisted.add(modes);
    return true;
  };
  await tester.runAsync(() async {
    final seeder = WebworkDocumentStore(
      backends: [storage],
      codecs: [
        const WebworkBundleDocumentCodec(),
        WebworkKdbxDocumentCodec(
          keys: TomKdbxKeyProvider()..setKeyFor(_secret, _key),
        ),
      ],
    );
    await seeder.create(_open, _document('1', 'Open'));
    await seeder.create(_closed, _document('2', 'Closed'));
    if (withSecret) await seeder.create(_secret, _document('3', 'Secret'));
    await storage.commit(
      _todos,
      TomChangeset.singleFile(
        utf8.encode(
          'todos:\n'
          '  - id: file-1\n'
          '    title: From the todo file\n'
          '    status: not-started\n',
        ),
      ),
    );
    app.workspace.openDocument(await app.lifecycle.open(_open));
  });
  return world;
}

Future<void> _pumpNotice(WidgetTester tester, _World world) async {
  addTearDown(world.app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: world.app,
        child: const Scaffold(body: WebworkGatheringNotice(areaId: 'todos')),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _refresh(WidgetTester tester, _World world) async {
  await tester.runAsync(world.app.gathering.refresh);
  await tester.pumpAndSettle();
}

List<String> _titles(WebworkGathered gathered) =>
    [for (final item in gathered.items) item.entry.payload.headline]..sort();

void main() {
  test('G1: the device key, the device index and its read-only store '
      '[1227]', () async {
    final device = TomDeviceSettings(
      locator: 'mem:/device.webwork.yaml',
      storage: TomMemoryStorage(TomMemoryRemote()),
    );
    device.areaGathering = {
      'todos': WebworkGatheringMode.everyDocument,
      'calendar': WebworkGatheringMode.loaded,
    };
    expect(device.areaGathering, {'todos': WebworkGatheringMode.everyDocument});
    device.areaGathering = const {};
    expect(device.areaGathering, isEmpty);

    final document = _document(
      '2',
      'Closed',
      more: [
        WebworkSection(
          id: '90000009-0000-4000-9000-0000000b5400',
          headline: 'Bank',
          type: WebworkBodyKind.password,
          content: {'username': 'ada', 'password': 'Okapi-password-secret'},
        ),
      ],
    );
    final index = WebworkDeviceItemRecords()
      ..put(_closed, document)
      ..put(_secret, _document('3', 'Secret'));
    final indexed = index.documents[_closed]!;
    expect(
      [for (final i in indexed.items) i.item.headline],
      ['Closed first', 'Closed second'],
    );
    expect(indexed.sections.values, ['Closed list']);
    final text = index.encode();
    expect(text, isNot(contains('Okapi-password-secret')));
    expect(text, isNot(contains('Bank')));
    expect(text, isNot(contains('Secret first')), reason: 'KDBX: memory only');
    expect(index.documents[_secret]!.encrypted, isTrue);
    expect(index.sizeInBytes, utf8.encode(text).length);

    final reread = WebworkDeviceItemRecords()..adopt(text);
    expect(reread.documents.keys, [_closed]);
    expect(reread.locatorOfItem('2a'), _closed);

    final store = WebworkDeviceIndexItemStore(index);
    expect(store.readOnly, isTrue);
    expect(() => store.write(_todo('x', 'x')), throwsUnsupportedError);
    final items = await WebworkItemIndex.load(
      stores: [WebworkIndexedStore(store, WebworkIndexSource.deviceIndex)],
    );
    addTearDown(items.dispose);
    expect(items.entries, hasLength(4));
    expect(
      () => items.setStatus('2a', TomTodoStatus.completed, on: DateTime(2026)),
      throwsStateError,
    );
  });

  testWidgets('G2: the loaded stores by default; the area says what it does '
      'not show [1227]', (tester) async {
    final world = await _world(tester);
    await _pumpNotice(tester, world);
    await _refresh(tester, world);
    final gathered = webworkGather(world.app, 'todos');
    expect(gathered.mode, WebworkGatheringMode.loaded);
    expect(_titles(gathered), [
      'From the todo file',
      'Open first',
      'Open second',
    ]);
    expect(gathered.notShown, {_closed});
    expect(
      find.text(
        'Items of 1 document that is not open are not shown: open it, or '
        'gather from every document.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(WebworkGatheringKeys.everyDocument), findsOneWidget);
    expect(world.app.gathering.index.documents, isEmpty);
  });

  testWidgets('G3: every document — the device index fills, its items show, '
      'opening one loads its document [1227]', (tester) async {
    final world = await _world(tester);
    await _pumpNotice(tester, world);
    await _refresh(tester, world);
    await tester.tap(find.byKey(WebworkGatheringKeys.everyDocument));
    // The button's reading runs here, in the test's clock: pump until done.
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      if (!world.app.gathering.reading &&
          world.app.gathering.index.documents.isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(world.persisted.last, {'todos': WebworkGatheringMode.everyDocument});
    final gathered = webworkGather(world.app, 'todos');
    expect(_titles(gathered), [
      'Closed first',
      'Closed second',
      'From the todo file',
      'Open first',
      'Open second',
    ]);
    expect(gathered.notShown, isEmpty);
    final closedItem = gathered.items.singleWhere(
      (i) => i.entry.payload.headline == 'Closed first',
    );
    expect(closedItem.fromDeviceIndex, isTrue);
    expect(closedItem.locator, _closed);
    expect(find.byKey(WebworkGatheringKeys.notice), findsNothing);
    // Another area still gathers the loaded stores.
    expect(_titles(webworkGather(world.app, 'calendar')), [
      'From the todo file',
      'Open first',
      'Open second',
    ]);

    final context = tester.element(find.byType(WebworkGatheringNotice));
    late bool opened;
    await tester.runAsync(() async {
      opened = await webworkOpenGatheredItem(context, world.app, closedItem);
    });
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(world.app.workspace.documents.containsKey(_closed), isTrue);
    expect(world.app.tabs.activeTab?.documentLocator, _closed);
    // Open now: its items come from the document, not the index.
    final after = webworkGather(world.app, 'todos');
    expect(
      after.items
          .where((i) => i.entry.payload.headline == 'Closed first')
          .single
          .fromDeviceIndex,
      isFalse,
    );
  });

  testWidgets('G4: a locked KDBX document is said, and read once unlocked '
      '[1227]', (tester) async {
    final world = await _world(tester, withSecret: true);
    await _pumpNotice(tester, world);
    await tester.runAsync(
      () => world.app.gathering.setMode(
        'todos',
        WebworkGatheringMode.everyDocument,
      ),
    );
    await _refresh(tester, world);
    expect(world.app.gathering.index.locked, {_secret});
    final locked = webworkGather(world.app, 'todos');
    expect(locked.locked, {_secret});
    expect(_titles(locked), isNot(contains('Secret first')));
    expect(
      find.text(
        '1 encrypted document is locked: its items are read once it is '
        'unlocked.',
      ),
      findsOneWidget,
    );

    world.provider.setKeyFor(_secret, _key);
    await _refresh(tester, world);
    expect(world.app.gathering.index.locked, isEmpty);
    expect(
      _titles(webworkGather(world.app, 'todos')),
      contains('Secret first'),
    );
    expect(
      world.app.gathering.index.encode(),
      isNot(contains('Secret first')),
      reason: 'an encrypted document stays in memory',
    );

    // With the loaded stores, a KDBX document not open is said too.
    await tester.runAsync(
      () => world.app.gathering.setMode('todos', WebworkGatheringMode.loaded),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('1 of them is encrypted: its items show once it is unlocked.'),
      findsOneWidget,
    );
  });

  testWidgets('G5: the background reading does not hold the UI [1227]', (
    tester,
  ) async {
    final world = await _world(tester);
    await _pumpNotice(tester, world);
    await tester.runAsync(
      () => world.app.gathering.setMode(
        'todos',
        WebworkGatheringMode.everyDocument,
      ),
    );
    await _refresh(tester, world);
    world.storage.hold = Completer<void>();
    late Future<void> reading;
    await tester.runAsync(() async {
      reading = world.app.gathering.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    // The frames go on while the listing waits.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(world.app.gathering.reading, isTrue);
    expect(find.byKey(WebworkGatheringKeys.reading), findsOneWidget);
    expect(
      find.text('Reading the documents of your locations…'),
      findsOneWidget,
    );
    world.storage.hold!.complete();
    await tester.runAsync(() => reading);
    await tester.pumpAndSettle();
    expect(world.app.gathering.reading, isFalse);
    expect(find.byKey(WebworkGatheringKeys.reading), findsNothing);
  });

  testWidgets('G6: Configuration\'s setting is kept on the device; the state '
      'line shows the index\'s size [1227]', (tester) async {
    final world = await _world(tester);
    addTearDown(world.app.dispose);
    await w17.loadValues(tester, world.app);
    expect(
      webworkDeviceConfigurationIds,
      contains(WebworkConfigurationIds.areaGathering),
    );
    await w17.setSetting(
      tester,
      world.app,
      WebworkConfigurationIds.areaGathering,
      'boards',
      'everyDocument',
    );
    expect(
      world.app.gathering.modeOf('boards'),
      WebworkGatheringMode.everyDocument,
    );
    expect(world.persisted.last, {
      'todos': WebworkGatheringMode.loaded,
      'reminders': WebworkGatheringMode.loaded,
      'calendar': WebworkGatheringMode.loaded,
      'boards': WebworkGatheringMode.everyDocument,
    });
    await _refresh(tester, world);
    final state = w17.said(
      await w17.stateOf(
        tester,
        world.app,
        WebworkConfigurationIds.areaGathering,
      ),
    );
    final size = (world.app.gathering.indexSize / 1024).toStringAsFixed(1);
    expect(
      state,
      contains('The index on this device holds 2 documents, $size KB.'),
    );
  });

  testWidgets('G7: graded none, the notice\'s button and opening an item '
      'are refused [1227]', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.gathering.everyDocumentButton': TomAuthState.none,
        'tom_webwork_ui.gathering.openItemButton': TomAuthState.none,
      },
      () async {
        final world = await _world(tester);
        await _pumpNotice(tester, world);
        await _refresh(tester, world);
        expect(find.byKey(WebworkGatheringKeys.notice), findsOneWidget);
        expect(find.byKey(WebworkGatheringKeys.everyDocument), findsNothing);
        final item = webworkGather(
          world.app,
          'todos',
        ).items.firstWhere((i) => i.locator == _open);
        final context = tester.element(find.byType(WebworkGatheringNotice));
        late bool opened;
        await tester.runAsync(() async {
          opened = await webworkOpenGatheredItem(context, world.app, item);
        });
        expect(opened, isFalse);
      },
    );
  });
}
