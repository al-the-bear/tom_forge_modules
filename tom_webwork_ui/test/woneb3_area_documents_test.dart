/// 07_woneb3 — the predefined documents of the shortcut areas (D4 §2.1): the
/// personal journal, the contacts document and the idea inbox.
///
/// - P1: the synced `areaDocuments` group reads, writes and refuses as the
///   other groups do; the well-known names in every container form;
/// - P2: first use creates the document where the settings sync from, with
///   one section of the area's type, records the choice and opens it;
/// - P3: with no remote place, first use asks to add a repository or to
///   choose a folder on this device, and creates nothing silently;
/// - P4: adding a repository scans it: with several candidates the user picks
///   one or none, with the Configuration hint;
/// - P5: a `.vcf` found is offered for import into the contacts document,
///   created first when there is none;
/// - P6: a missing document is said, with Create it again and Choose another;
/// - P7: Configuration ends with the area documents group, a row per area;
/// - P8: graded none, the buttons of first use, the notice and the import are
///   not offered.
library;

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
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _remote = 'mem:/w/r/';
const _repository = 'mem:/w/b/';

/// The memory backend with folders: a locator ending in `/` lists the
/// containers below it, one level at a time.
class _FolderStorage extends TomMemoryStorage {
  _FolderStorage(super.remote);

  final Set<String> containers = {};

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
    final seen = <String, TomStorageEntry>{};
    for (final container in containers) {
      if (!container.startsWith(locator)) continue;
      final rest = container.substring(locator.length);
      final cut = rest.indexOf('/');
      final name = cut < 0 ? rest : rest.substring(0, cut);
      final isFile = cut < 0 && !name.endsWith('.webwork');
      seen[name] = TomStorageEntry(
        name: cut < 0 ? name : '$name/',
        path: name,
        kind: isFile ? TomEntryKind.file : TomEntryKind.directory,
      );
    }
    return seen.values.toList();
  }

  void seed(String locator, String text) =>
      remote.apply(locator, TomChangeset.singleFile(utf8.encode(text)), null);
}

class _Actions
    implements
        WebworkShellActions,
        WebworkLocationPicker,
        WebworkLocationBrowser {
  TomStorageLocation picked = const TomStorageLocation(
    locator: _repository,
    displayName: 'Notes',
  );
  final registered = <TomStorageLocation>[];

  @override
  Future<TomStorageLocation?> pickLocation(BuildContext context) async =>
      picked;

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

class _Harness {
  _Harness(this.app, this.storage, this.actions);

  final WebworkAppState app;
  final _FolderStorage storage;
  final _Actions actions;
  final persisted = <WebworkAreaDocuments>[];
  var _ids = 0;

  // Distinct in their first eight characters, as UUIDs are.
  String newId() =>
      '${(++_ids).toString().padLeft(8, '0')}-0000-4000-9000-0000000b5300';
}

Future<_Harness> _pump(
  WidgetTester tester, {
  String? remoteFolder,
  Widget Function(_Harness harness)? body,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final storage = _FolderStorage(TomMemoryRemote());
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: [storage]),
    keys: keys,
    settingsStorage: WebworkSettingsStorageStatus(
      location: 'settings.webwork.kdbx',
      remoteFolder: remoteFolder,
    ),
  );
  addTearDown(app.dispose);
  final actions = _Actions();
  app.actions = actions;
  final harness = _Harness(app, storage, actions);
  app.areaDocuments.persist = (documents) async {
    harness.persisted.add(documents);
    return true;
  };
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: Scaffold(
          body:
              body?.call(harness) ??
              WebworkAreaDocumentGate(
                kind: WebworkAreaDocumentKind.personalJournal,
                newId: harness.newId,
                builder: (context, locator) => Text('open $locator'),
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

/// Taps [finder] and lets the storage work run.
Future<void> _tapAndRun(
  WidgetTester tester,
  Finder finder, {
  bool Function()? until,
}) async {
  await tester.runAsync(() async {
    await tester.tap(finder);
    for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

/// Lets work begun inside `runAsync` go on after a tap: its continuations
/// need real time.
Future<void> _settleReal(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

const _vcard =
    'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:urn:uuid:ada\r\nFN:Ada Lovelace\r\n'
    'END:VCARD\r\nBEGIN:VCARD\r\nVERSION:4.0\r\nUID:urn:uuid:alan\r\n'
    'FN:Alan Turing\r\nEND:VCARD\r\n';

void main() {
  test('P1: the areaDocuments group and the well-known names [1226]', () {
    const kind = WebworkAreaDocumentKind.contacts;
    final documents = WebworkAreaDocuments.defaults.withLocator(
      kind,
      'github:me/notes/contacts.webwork.kdbx',
    );
    expect(WebworkAreaDocuments.defaults.encode(), isEmpty);
    final fragment = documents.encode();
    expect(
      fragment,
      contains('contacts: "github:me/notes/contacts.webwork.kdbx"'),
    );
    expect(WebworkAreaDocuments.decode(fragment), documents);
    expect(documents.withLocator(kind, null), WebworkAreaDocuments.defaults);
    expect(
      () => WebworkAreaDocuments.decode('journal: x'),
      throwsA(isA<WebworkFormatException>()),
    );
    expect(
      () => WebworkAreaDocuments.decode('ideas: [1]'),
      throwsA(isA<WebworkFormatException>()),
    );
    for (final name in [
      'ideas.webwork',
      'ideas.webwork/',
      'ideas.webwork.zip',
      'ideas.webwork.kdbx',
    ]) {
      expect(WebworkAreaDocumentKind.ideas.isWellKnownName(name), isTrue);
    }
    expect(WebworkAreaDocumentKind.ideas.isWellKnownName('ideas.md'), isFalse);
    expect(
      WebworkAreaDocumentKind.ideas.isWellKnownName('my-ideas.webwork'),
      isFalse,
    );
    expect(
      [for (final k in WebworkAreaDocumentKind.values) k.section],
      [
        WebworkBodyKind.journal,
        WebworkBodyKind.contacts,
        WebworkBodyKind.mindmap,
      ],
    );
  });

  testWidgets('P2: first use creates the document where the settings sync '
      'from [1226]', (tester) async {
    final h = await _pump(tester, remoteFolder: _remote);
    expect(find.text('No document chosen yet.'), findsOneWidget);
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.createAgain(
          WebworkAreaDocumentKind.personalJournal,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkAreaDocumentKeys.firstUseDialog), findsOneWidget);
    expect(find.textContaining('syncs like them: mem:/w/r/.'), findsOneWidget);
    expect(find.byKey(WebworkAreaDocumentKeys.addRepository), findsNothing);
    expect(find.byKey(WebworkAreaDocumentKeys.localFolder), findsNothing);

    const locator = '${_remote}personal-journal.webwork';
    await _tapAndRun(
      tester,
      find.byKey(WebworkAreaDocumentKeys.createAtDefault),
      until: () => h.app.workspace.documents.containsKey(locator),
    );
    final document = h.app.workspace.documents[locator]!;
    final root = document.sections[document.rootId]!;
    final section = document.sections[root.children.single.ref.sectionId]!;
    expect(section.type, WebworkBodyKind.journal);
    expect(section.headline, 'Personal journal');
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal),
      locator,
    );
    expect(
      h.persisted.last.locatorOf(WebworkAreaDocumentKind.personalJournal),
      locator,
    );
    expect(h.app.tabs.activeTab?.sectionId, section.id);
    expect(h.storage.containers, contains(locator));
    expect(find.text('open $locator'), findsOneWidget);
    expect(h.actions.registered, isEmpty);
  });

  testWidgets('P3: with no remote place first use asks for a repository or '
      'a folder on this device [1226]', (tester) async {
    final h = await _pump(tester);
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.createAgain(
          WebworkAreaDocumentKind.personalJournal,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkAreaDocumentKeys.createAtDefault), findsNothing);
    expect(find.textContaining('on this device only'), findsOneWidget);

    // Cancelled: nothing is created, nothing chosen.
    await tester.tap(find.byKey(WebworkAreaDocumentKeys.cancel));
    await tester.pumpAndSettle();
    expect(h.storage.containers, isEmpty);
    expect(h.persisted, isEmpty);

    // A folder on this device, picked explicitly: created there, not
    // registered.
    h.actions.picked = const TomStorageLocation(
      locator: 'mem:/w/local/',
      displayName: 'local',
    );
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.createAgain(
          WebworkAreaDocumentKind.personalJournal,
        ),
      ),
    );
    await tester.pumpAndSettle();
    const locator = 'mem:/w/local/personal-journal.webwork';
    await _tapAndRun(
      tester,
      find.byKey(WebworkAreaDocumentKeys.localFolder),
      until: () => h.app.workspace.documents.containsKey(locator),
    );
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal),
      locator,
    );
    expect(h.actions.registered, isEmpty);
  });

  testWidgets('P3b: Add a repository registers it, then creates the document '
      'there [1226]', (tester) async {
    final h = await _pump(tester);
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.createAgain(
          WebworkAreaDocumentKind.personalJournal,
        ),
      ),
    );
    await tester.pumpAndSettle();
    const locator = '${_repository}personal-journal.webwork';
    await _tapAndRun(
      tester,
      find.byKey(WebworkAreaDocumentKeys.addRepository),
      until: () => h.app.workspace.documents.containsKey(locator),
    );
    expect(h.actions.registered.single.locator, _repository);
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal),
      locator,
    );
  });

  testWidgets('P4: an added repository is scanned; with several candidates '
      'the user picks one or none [1226]', (tester) async {
    late BuildContext captured;
    final h = await _pump(
      tester,
      body: (_) => Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.expand();
        },
      ),
    );
    final empty = WebworkDocument.of(
      rootId: '00000001-0000-4000-9000-0000000b5301',
      sections: [
        WebworkSection(
          id: '00000001-0000-4000-9000-0000000b5301',
          headline: 'Ideas',
          type: WebworkBodyKind.container,
        ),
      ],
    );
    await tester.runAsync(() async {
      await h.app.lifecycle.create('${_repository}ideas.webwork', empty);
      await h.app.lifecycle.create('${_repository}old/ideas.webwork', empty);
      await h.app.lifecycle.create(
        '${_repository}personal-journal.webwork',
        empty,
      );
    });

    late Future<bool> registering;
    await tester.runAsync(() async {
      registering = webworkRegisterLocation(
        captured,
        h.app,
        const TomStorageLocation(locator: _repository, displayName: 'Notes'),
      );
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    // The journal: one candidate, declined with None.
    expect(
      find.byKey(WebworkAreaDocumentKeys.candidatesDialog),
      findsOneWidget,
    );
    expect(
      find.text('Use the personal journal document found in Notes?'),
      findsOneWidget,
    );
    expect(find.textContaining('area documents group'), findsOneWidget);
    await tester.tap(find.byKey(WebworkAreaDocumentKeys.none));
    await _settleReal(tester);
    // The idea inbox: two candidates, one picked.
    expect(
      find.text('Use the idea inbox document found in Notes?'),
      findsOneWidget,
    );
    expect(
      find.byKey(
        WebworkAreaDocumentKeys.candidate('${_repository}ideas.webwork'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.candidate('${_repository}old/ideas.webwork'),
      ),
    );
    await _settleReal(tester);
    await tester.runAsync(() => registering);
    expect(await tester.runAsync(() => registering), isTrue);
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.ideas),
      '${_repository}old/ideas.webwork',
    );
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal),
      isNull,
      reason: 'None keeps the area without a document',
    );
  });

  testWidgets('P5: a .vcf found is offered for import into the contacts '
      'document, created first [1226]', (tester) async {
    late BuildContext captured;
    final h = await _pump(
      tester,
      remoteFolder: _remote,
      body: (_) => Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.expand();
        },
      ),
    );
    h.storage
      ..seed('${_repository}people.vcf', _vcard)
      ..containers.add('${_repository}people.vcf');
    late Future<void> scanning;
    await tester.runAsync(() async {
      scanning = webworkScanRepository(
        captured,
        h.app,
        const TomStorageLocation(locator: _repository, displayName: 'Notes'),
        newId: h.newId,
      );
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkAreaDocumentKeys.importDialog), findsOneWidget);
    expect(find.text('Import the contacts in people.vcf?'), findsOneWidget);
    expect(
      find.textContaining('Your contacts document is created first.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(WebworkAreaDocumentKeys.import));
    await _settleReal(tester);
    // First use of the contacts document, at the settings' place.
    const locator = '${_remote}contacts.webwork';
    await _tapAndRun(
      tester,
      find.byKey(WebworkAreaDocumentKeys.createAtDefault),
      until: () => h.app.workspace.documents.containsKey(locator),
    );
    // D41 §4: the review comes first, and Import applies it.
    await _settleReal(tester);
    expect(find.text('2 new contacts'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-vcf-import-apply')));
    await _settleReal(tester);
    await tester.runAsync(() => scanning);
    await tester.pumpAndSettle();
    final document = h.app.workspace.documents[locator]!;
    final section = document.sections.values.singleWhere(
      (s) => s.type == WebworkBodyKind.contacts,
    );
    final records = section.content['contacts']! as List;
    expect(records, hasLength(2));
    expect(
      find.text('Contacts imported: 2 added, 0 updated, 0 not readable.'),
      findsOneWidget,
    );
    expect(
      h.app.workspace.isDirty(locator),
      isTrue,
      reason: 'imported, unsaved',
    );
  });

  testWidgets('P6: a missing document is said, with Create it again and '
      'Choose another [1226]', (tester) async {
    final h = await _pump(tester, remoteFolder: _remote);
    const gone = '${_remote}personal-journal.webwork';
    h.app.recentDocuments.record('${_remote}diary.webwork');
    await tester.runAsync(() async {
      await h.app.areaDocuments.choose(
        WebworkAreaDocumentKind.personalJournal,
        gone,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(
      find.text(
        'The personal journal document is missing: nothing is stored at '
        '$gone.',
      ),
      findsOneWidget,
    );
    expect(find.text('Create it again'), findsOneWidget);

    // Choose another: the recent documents are offered.
    await tester.tap(
      find.byKey(
        WebworkAreaDocumentKeys.chooseAnother(
          WebworkAreaDocumentKind.personalJournal,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkAreaDocumentKeys.chooseDialog), findsOneWidget);
    await tester.tap(
      find.byKey(WebworkAreaDocumentKeys.offered('${_remote}diary.webwork')),
    );
    await tester.pumpAndSettle();
    expect(
      h.app.areaDocuments.locatorOf(WebworkAreaDocumentKind.personalJournal),
      '${_remote}diary.webwork',
    );

    // Create it again: the document is made anew at the settings' place.
    await tester.runAsync(() async {
      await h.app.areaDocuments.choose(
        WebworkAreaDocumentKind.personalJournal,
        gone,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create it again'));
    await tester.pumpAndSettle();
    await _tapAndRun(
      tester,
      find.byKey(WebworkAreaDocumentKeys.createAtDefault),
      until: () => h.app.workspace.documents.containsKey(gone),
    );
    expect(find.text('open $gone'), findsOneWidget);
  });

  testWidgets('P7: Configuration ends with the area documents group [1226]', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      body: (_) => const SingleChildScrollView(
        child: WebworkAreaDocumentsSettingsSection(),
      ),
    );
    await tester.runAsync(() async {
      await h.app.areaDocuments.choose(
        WebworkAreaDocumentKind.contacts,
        'github:me/notes/contacts.webwork.kdbx',
      );
    });
    await tester.pumpAndSettle();
    for (final kind in WebworkAreaDocumentKind.values) {
      expect(find.byKey(WebworkAreaDocumentKeys.row(kind)), findsOneWidget);
    }
    expect(find.text('Personal journal'), findsOneWidget);
    expect(find.text('Idea inbox'), findsOneWidget);
    expect(find.text('No document chosen yet.'), findsNWidgets(2));
    expect(find.text('contacts'), findsOneWidget);
    expect(
      webworkConfigurationDescriptions.map((d) => d.id),
      contains(WebworkConfigurationIds.areaDocuments),
    );
    expect(webworkAreaDocumentsConfigurationIds, [
      WebworkConfigurationIds.areaDocuments,
    ]);
  });

  testWidgets('P8: graded none, the buttons are not offered [1226]', (
    tester,
  ) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.areaDocuments.chooseButton': TomAuthState.none,
        'tom_webwork_ui.areaDocuments.addRepositoryButton': TomAuthState.none,
        'tom_webwork_ui.areaDocuments.importButton': TomAuthState.none,
      },
      () async {
        final h = await _pump(tester);
        expect(
          find.byKey(
            WebworkAreaDocumentKeys.chooseAnother(
              WebworkAreaDocumentKind.personalJournal,
            ),
          ),
          findsNothing,
        );
        await tester.tap(
          find.byKey(
            WebworkAreaDocumentKeys.createAgain(
              WebworkAreaDocumentKind.personalJournal,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(WebworkAreaDocumentKeys.addRepository), findsNothing);
        expect(find.byKey(WebworkAreaDocumentKeys.localFolder), findsOneWidget);
        await tester.tap(find.byKey(WebworkAreaDocumentKeys.cancel));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(WebworkAreaDocumentGate));
        h.storage.seed('${_repository}a.vcf', _vcard);
        late Future<bool> offering;
        await tester.runAsync(() async {
          offering = webworkOfferContactsImport(
            context,
            h.app,
            '${_repository}a.vcf',
            storage: h.storage,
          );
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();
        expect(find.byKey(WebworkAreaDocumentKeys.import), findsNothing);
        await tester.tap(find.byKey(WebworkAreaDocumentKeys.skipImport));
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => offering), isFalse);
      },
    );
  });
}
