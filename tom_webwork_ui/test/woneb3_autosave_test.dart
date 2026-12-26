/// 06_woneb3: device-local autosave and the explicit Save (D4 §4.3).
///
/// What these pin, through the running shell:
///
/// - A1: an edit's local copy is written about two seconds after it, then at
///   the interval while editing goes on; storage is not written;
/// - A2: a killed app loses nothing — a new app over the same device opens
///   the document with the unsaved changes, unsaved;
/// - A3: an encrypted document's copy is encrypted, and comes back with the
///   key;
/// - A4: Save drops the copy and is the one write to storage;
/// - A5: a copy applied after another device saved keeps both and records
///   the conflict as a sync merge's;
/// - A6: the tab and the status line say "unsaved — kept on this device";
/// - A7: quitting asks whether to save now; Keep quits with the copy
///   written, Save now saves, Cancel stays; Save all lists the documents;
/// - A8: the dialogs' buttons are drawn as their grades say;
/// - A9: a copy that cannot be read does not stand between the user and the
///   stored document: it opens, the copy is set aside, a notice says so;
/// - A10: a copy that cannot be written makes the document "unsaved — not
///   kept on this device", which is work at risk on leaving; a kept one is
///   not;
/// - A11: Save as takes the unsaved work along and drops the source's copy.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = 'mem:/w/handbook.webwork';
const kdbxLocator = 'mem:/w/vault.webwork.kdbx';
const idRoot = '0b3a0000-0000-4000-9000-000000000001';
const idIntro = '0b3a0000-0000-4000-9000-000000000002';
const secret = 'Okapi-unsaved-sentence';

Credentials get documentKey =>
    Credentials(ProtectedValue.fromString('woneb3-autosave'));

WebworkDocument handbook() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: idIntro))],
    ),
    WebworkSection(
      id: idIntro,
      headline: 'Intro',
      type: WebworkBodyKind.richtext,
      content: const {'text': 'Hello.'},
    ),
  ],
);

/// A medium whose writes fail while [failing] is set: a full disk.
class FailingMedium extends TomMemoryBundleMedium {
  bool failing = false;

  @override
  Future<void> writeBytes(String path, Uint8List bytes) async {
    if (failing) throw const FileSystemLikeException();
    return super.writeBytes(path, bytes);
  }
}

class FileSystemLikeException implements Exception {
  const FileSystemLikeException();
}

/// One device: its local-copies medium, over a remote other devices share.
class Device {
  Device(this.remote, {TomBundleMedium? copies})
    : copies = copies ?? TomMemoryBundleMedium();

  final TomMemoryRemote remote;
  final TomBundleMedium copies;

  WebworkAppState app() {
    final keys = WebworkKeyController(
      provider: TomKdbxKeyProvider(defaultKey: documentKey),
      store: TomInMemoryKeyStore(),
    );
    return WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(
        keys: keys,
        backends: [TomMemoryStorage(remote)],
        codecs: [
          const WebworkBundleDocumentCodec(),
          WebworkKdbxDocumentCodec(
            keys: TomKdbxKeyProvider(defaultKey: documentKey),
          ),
        ],
        localCopiesMedium: copies,
      ),
      keys: keys,
    );
  }
}

/// Stores [document] at [at] once, as another device would have.
Future<void> seed(TomMemoryRemote remote, String at) => WebworkDocumentStore(
  backends: [TomMemoryStorage(remote)],
  codecs: [
    const WebworkBundleDocumentCodec(),
    WebworkKdbxDocumentCodec(keys: TomKdbxKeyProvider(defaultKey: documentKey)),
  ],
).create(at, handbook());

/// What storage holds at [at] now, read by a device of its own.
Future<WebworkDocument> stored(TomMemoryRemote remote, String at) async =>
    (await WebworkDocumentStore(
      backends: [TomMemoryStorage(remote)],
      codecs: [
        const WebworkBundleDocumentCodec(),
        WebworkKdbxDocumentCodec(
          keys: TomKdbxKeyProvider(defaultKey: documentKey),
        ),
      ],
    ).open(at)).document;

Future<WebworkAppState> pumpShell(
  WidgetTester tester,
  Device device, {
  String at = locator,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = device.app();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  final open = (await tester.runAsync(() => app.lifecycle.open(at)))!;
  app.workspace.openDocument(open);
  app.tabs.openSection(locator: at, sectionId: idIntro);
  await tester.pumpAndSettle();
  return app;
}

String? introOf(WebworkDocument document) =>
    document.sections[idIntro]!.content['text'] as String?;

void edit(WebworkAppState app, String text, {String at = locator}) =>
    app.workspace.documents[at]!.updateContent(idIntro, {'text': text});

void main() {
  testWidgets('A1: the copy is written about two seconds after an edit, '
      'then at the interval; storage is not written', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final device = Device(remote);
    final app = await pumpShell(tester, device);
    final copies = app.lifecycle.localCopies!;

    edit(app, 'First.');
    await tester.pump(const Duration(seconds: 1));
    expect(app.autosave!.isPending(locator), isTrue);
    expect(await tester.runAsync(() => copies.has(locator)), isFalse);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final first = (await tester.runAsync(() => copies.read(locator)))!;
    expect(introOf(first.document), 'First.');

    // Editing goes on: the next write waits for the interval (5 s).
    edit(app, 'Second.');
    await tester.pump(const Duration(seconds: 3));
    expect(app.autosave!.isPending(locator), isTrue);
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final second = (await tester.runAsync(() => copies.read(locator)))!;
    expect(introOf(second.document), 'Second.');

    expect(
      introOf((await tester.runAsync(() => stored(remote, locator)))!),
      'Hello.',
      reason: 'nothing reaches storage without Save',
    );
  });

  for (final at in const [locator, kdbxLocator]) {
    testWidgets('A2/A3: $at — a killed app loses nothing; the unsaved '
        'changes come back unsaved', (tester) async {
      final remote = TomMemoryRemote();
      await tester.runAsync(() => seed(remote, at));
      final device = Device(remote);
      final first = await pumpShell(tester, device, at: at);
      edit(first, secret, at: at);
      await tester.runAsync(() => first.autosave!.flush());

      if (at == kdbxLocator) {
        final name = WebworkLocalCopies.nameOf(at);
        final bytes = (await tester.runAsync(
          () => device.copies.readBytes('$name.copy'),
        ))!;
        expect(latin1.decode(bytes).contains(secret), isFalse);
      }

      // The app is killed: nothing is saved, nothing quits cleanly (the
      // first state is disposed at tear-down, after the second has opened).
      await tester.pumpWidget(const SizedBox());

      final second = await pumpShell(tester, device, at: at);
      final document = second.workspace.documents[at]!;
      expect(introOf(document), secret);
      expect(document.dirty, isTrue);
      expect(
        introOf((await tester.runAsync(() => stored(remote, at)))!),
        'Hello.',
      );
    });
  }

  testWidgets('A4: Save drops the copy and is the one write', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final app = await pumpShell(tester, Device(remote));
    edit(app, 'Saved now.');
    await tester.runAsync(() => app.autosave!.flush());
    expect(
      await tester.runAsync(() => app.lifecycle.localCopies!.has(locator)),
      isTrue,
    );

    await tester.runAsync(
      () => app.lifecycle.save(app.workspace.openDocuments[locator]!),
    );
    expect(
      await tester.runAsync(() => app.lifecycle.localCopies!.has(locator)),
      isFalse,
    );
    expect(
      introOf((await tester.runAsync(() => stored(remote, locator)))!),
      'Saved now.',
    );
  });

  testWidgets('A5: a copy applied after another device saved keeps both and '
      'records the conflict', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final device = Device(remote);
    final first = await pumpShell(tester, device);
    edit(first, 'Mine.');
    first.workspace.documents[locator]!.updateHeadline(idRoot, 'My handbook');
    await tester.runAsync(() => first.autosave!.flush());
    await tester.pumpWidget(const SizedBox());

    final other = Device(remote).app();
    addTearDown(other.dispose);
    await tester.runAsync(() async {
      final open = await other.lifecycle.open(locator);
      open.document.updateContent(idIntro, const {'text': 'Theirs.'});
      await other.lifecycle.save(open);
    });

    final second = await pumpShell(tester, device);
    final document = second.workspace.documents[locator]!;
    expect(document.sections[idRoot]!.headline, 'My handbook');
    expect(second.sync.aggregate.conflictCount, greaterThan(0));
  });

  testWidgets('A6: the tab and the status line say the unsaved changes are '
      'kept on this device', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final app = await pumpShell(tester, Device(remote));
    edit(app, 'Unsaved.');
    await tester.pumpAndSettle();
    expect(find.text('unsaved — kept on this device'), findsWidgets);
    final dot = find.byWidgetPredicate(
      (w) =>
          w is Tooltip &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('tom.area.dirty.'),
    );
    expect(dot, findsWidgets);
    expect(
      tester.widget<Tooltip>(dot.first).message,
      'unsaved — kept on this device',
    );
  });

  group('A7: quitting and Save all', () {
    Future<WebworkAppState> dirtyShell(WidgetTester tester) async {
      final remote = TomMemoryRemote();
      await tester.runAsync(() => seed(remote, locator));
      final app = await pumpShell(tester, Device(remote));
      edit(app, 'Unsaved.');
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('Keep quits with the copy written', (tester) async {
      final app = await dirtyShell(tester);
      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('webwork-quit-unsaved')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('webwork-unsaved-document-handbook')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('webwork-quit-keep')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(await response, AppExitResponse.exit);
      expect(
        await tester.runAsync(() => app.lifecycle.localCopies!.has(locator)),
        isTrue,
      );
      expect(app.workspace.documents[locator]!.dirty, isTrue);
    });

    testWidgets('Cancel stays', (tester) async {
      await dirtyShell(tester);
      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('webwork-quit-cancel')));
      await tester.pumpAndSettle();
      expect(await response, AppExitResponse.cancel);
    });

    testWidgets('Save now saves, then quits', (tester) async {
      final app = await dirtyShell(tester);
      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('webwork-quit-save')));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
      }
      expect(await response, AppExitResponse.exit);
      expect(app.workspace.documents[locator]!.dirty, isFalse);
    });

    testWidgets('Save all lists the unsaved documents first', (tester) async {
      final app = await dirtyShell(tester);
      await tester.tap(
        find.byKey(const Key('forge.actionBar.webwork.saveAll')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('webwork-save-all')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('webwork-unsaved-document-handbook')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('webwork-save-all-cancel')));
      await tester.pumpAndSettle();
      expect(app.workspace.documents[locator]!.dirty, isTrue);
    });
  });

  testWidgets('A8: a quit button graded none is left out, one graded '
      'disabled is shown and does nothing', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.unsaved.saveNowButton': TomAuthState.none,
        'tom_webwork_ui.unsaved.keepButton': TomAuthState.disabled,
      },
      () async {
        final remote = TomMemoryRemote();
        await tester.runAsync(() => seed(remote, locator));
        final app = await pumpShell(tester, Device(remote));
        edit(app, 'Unsaved.');
        await tester.pumpAndSettle();
        final response = tester.binding.handleRequestAppExit();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('webwork-quit-save')), findsNothing);
        expect(find.byKey(const Key('webwork-quit-keep')), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('webwork-quit-keep')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('webwork-quit-unsaved')), findsOneWidget);
        await tester.tap(find.byKey(const Key('webwork-quit-cancel')));
        await tester.pumpAndSettle();
        expect(await response, AppExitResponse.cancel);
      },
    );
  });

  testWidgets('A9: an unreadable copy is set aside and the stored document '
      'opens', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final device = Device(remote);
    final name = WebworkLocalCopies.nameOf(locator);
    await tester.runAsync(() async {
      await device.copies.writeBytes(
        '$name.json',
        Uint8List.fromList(utf8.encode(jsonEncode({'locator': locator}))),
      );
      await device.copies.writeBytes(
        '$name.copy',
        Uint8List.fromList(utf8.encode('not a container')),
      );
    });

    final app = await pumpShell(tester, device);
    final document = app.workspace.documents[locator]!;
    expect(introOf(document), 'Hello.');
    expect(document.dirty, isFalse);
    expect(
      await tester.runAsync(() => device.copies.exists('$name.copy')),
      isFalse,
    );
    expect(
      await tester.runAsync(() => device.copies.exists('$name.copy.aside')),
      isTrue,
    );
    expect(find.textContaining('could not be read'), findsOneWidget);
  });

  testWidgets('A10: a copy that cannot be written says so, and is work at '
      'risk on leaving', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final medium = FailingMedium();
    final app = await pumpShell(tester, Device(remote, copies: medium));
    edit(app, 'Kept.');
    await tester.runAsync(() => app.autosave!.flush());
    await tester.pumpAndSettle();
    expect(find.text('unsaved — kept on this device'), findsWidgets);
    expect(webworkWorkAtRisk(app), isFalse, reason: 'kept: comes back');

    medium.failing = true;
    edit(app, 'Not kept.');
    await tester.runAsync(() => app.autosave!.writeNow(locator));
    await tester.pumpAndSettle();
    expect(app.autosave!.failing.value, {locator});
    expect(find.text('unsaved — not kept on this device'), findsWidgets);
    expect(webworkWorkAtRisk(app), isTrue);

    medium.failing = false;
    await tester.runAsync(() => app.autosave!.writeNow(locator));
    await tester.pumpAndSettle();
    expect(app.autosave!.failing.value, isEmpty);
    expect(find.text('unsaved — kept on this device'), findsWidgets);
  });

  testWidgets('A11: Save as drops the source copy', (tester) async {
    final remote = TomMemoryRemote();
    await tester.runAsync(() => seed(remote, locator));
    final app = await pumpShell(tester, Device(remote));
    edit(app, 'Moved along.');
    await tester.runAsync(() => app.autosave!.flush());
    const target = 'mem:/w/handbook-copy.webwork.zip';
    await tester.runAsync(
      () =>
          app.lifecycle.convert(app.workspace.openDocuments[locator]!, target),
    );
    expect(
      await tester.runAsync(() => app.lifecycle.localCopies!.has(locator)),
      isFalse,
    );
    expect(
      introOf((await tester.runAsync(() => stored(remote, target)))!),
      'Moved along.',
    );
  });
}
