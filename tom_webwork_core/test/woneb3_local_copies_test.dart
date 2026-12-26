/// 06_woneb3: the device-local copies of documents with unsaved changes
/// (D4 §4.3, D3 §1.1 as amended).
///
/// What these pin:
///
/// - L1: a plaintext copy reads back with its unsaved changes and the stored
///   state it was made on top of, and writing it leaves the working document
///   as it was (dirty, same version);
/// - L2: a KDBX document's copy is encrypted under the document's key — its
///   bytes hold none of the text, and it reads back only with the key;
/// - L3: applying a copy to the document as storage holds it now keeps the
///   remote work saved since and the copy's changes; the same section
///   changed on both sides is a conflict, settled as a sync merge settles it;
/// - L4: a document never stored has a copy with an empty base;
/// - L5: drop removes every file of the copy; `locators` lists the copies;
/// - L7: an unreadable copy is set aside: no longer listed or read, kept
///   until Start fresh drops it;
/// - L6: on the desktop's directory medium a copy outlives the process that
///   wrote it: a medium opened afresh over the folder reads it back.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

const idRoot = '0b3c0000-0000-4000-9000-000000000001';
const idIntro = '0b3c0000-0000-4000-9000-000000000002';
const idNotes = '0b3c0000-0000-4000-9000-000000000003';

final t0 = DateTime.utc(2026, 12, 26, 9);

const secret = 'Zebra-Quokka-unsaved-paragraph';

Credentials get testKey =>
    Credentials(ProtectedValue.fromString('woneb3-local-copies'));

WebworkDocument seed() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      created: t0,
      updated: t0,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: idIntro)),
        WebworkChild(ref: WebworkRef(sectionId: idNotes)),
      ],
    ),
    WebworkSection(
      id: idIntro,
      headline: 'Introduction',
      type: WebworkBodyKind.richtext,
      created: t0,
      updated: t0,
      content: const {'text': 'Hello.'},
    ),
    WebworkSection(
      id: idNotes,
      headline: 'Notes',
      type: WebworkBodyKind.richtext,
      created: t0,
      updated: t0,
      content: const {'text': 'Nothing yet.'},
    ),
  ],
);

WebworkDocumentStore storeOver(TomMemoryStorage storage) =>
    WebworkDocumentStore(
      backends: [storage],
      codecs: [
        const WebworkBundleDocumentCodec(),
        WebworkKdbxDocumentCodec(keys: TomKdbxKeyProvider(defaultKey: testKey)),
      ],
    );

String? textOf(WebworkDocument document, String id) =>
    document.sections[id]?.content['text'] as String?;

void main() {
  for (final locator in const [
    'mem:handbook.webwork',
    'mem:handbook.webwork.zip',
    'mem:handbook.webwork.kdbx',
  ]) {
    test('L1: $locator — a copy reads back with its unsaved changes and '
        'its base, and the working document stays dirty', () async {
      final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
      await store.create(locator, seed(), now: t0);
      final open = await store.open(locator);
      open.document.updateContent(idIntro, const {'text': secret});
      final version = open.document.version;
      final copies = WebworkLocalCopies(
        medium: TomMemoryBundleMedium(),
        store: store,
      );

      await copies.write(open);

      expect(open.document.dirty, isTrue, reason: 'still unsaved');
      expect(open.document.version, version, reason: 'not bumped');
      expect(await copies.has(locator), isTrue);
      final copy = (await copies.read(locator))!;
      expect(textOf(copy.document, idIntro), secret);
      expect(textOf(copy.base, idIntro), 'Hello.');
      expect(copy.head, open.head);
    });
  }

  test('L2: a KDBX copy is encrypted under the document key', () async {
    const locator = 'mem:vault.webwork.kdbx';
    final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
    await store.create(locator, seed(), now: t0);
    final open = await store.open(locator);
    open.document.updateContent(idIntro, const {'text': secret});
    final medium = TomMemoryBundleMedium();
    await WebworkLocalCopies(medium: medium, store: store).write(open);

    final name = WebworkLocalCopies.nameOf(locator);
    final bytes = await medium.readBytes('$name.copy');
    expect(latin1.decode(bytes).contains(secret), isFalse);
    expect(latin1.decode(bytes).contains('Introduction'), isFalse);

    final keyless = WebworkLocalCopies(
      medium: medium,
      store: WebworkDocumentStore(
        backends: const [],
        codecs: [WebworkKdbxDocumentCodec(keys: TomKdbxKeyProvider())],
      ),
    );
    await expectLater(keyless.read(locator), throwsA(anything));
    final copy = await WebworkLocalCopies(
      medium: medium,
      store: store,
    ).read(locator);
    expect(textOf(copy!.document, idIntro), secret);
  });

  test('L3: applying a copy after another device saved keeps both sides; '
      'the same section changed on both is a conflict', () async {
    const locator = 'mem:shared.webwork.kdbx';
    final remote = TomMemoryRemote();
    final mine = storeOver(TomMemoryStorage(remote));
    final theirs = storeOver(TomMemoryStorage(remote));
    await mine.create(locator, seed(), now: t0);

    // This device edits and its copy is kept; then the app dies unsaved.
    final working = await mine.open(locator);
    working.document.updateContent(idIntro, const {'text': 'Mine.'});
    working.document.updateHeadline(idNotes, 'My notes');
    final medium = TomMemoryBundleMedium();
    await WebworkLocalCopies(medium: medium, store: mine).write(working);

    // Meanwhile another device saves a change to the same section and one
    // to another.
    final other = await theirs.open(locator);
    other.document.updateContent(idIntro, const {'text': 'Theirs.'});
    other.document.updateContent(idNotes, const {'text': 'Their notes.'});
    await theirs.save(other, now: t0.add(const Duration(minutes: 1)));

    // The next start opens the stored state and applies the copy.
    final reopened = await mine.open(locator);
    final conflicts = await WebworkLocalCopies(
      medium: medium,
      store: mine,
    ).applyTo(reopened);

    final doc = reopened.document;
    expect(doc.dirty, isTrue, reason: 'the restored work is unsaved');
    expect(doc.sections[idNotes]!.headline, 'My notes', reason: 'mine kept');
    expect(textOf(doc, idNotes), 'Their notes.', reason: 'theirs kept');
    expect(conflicts, isNotNull);
    expect(conflicts!.map((c) => c.anchor), contains(idIntro));

    // Save converges: one commit, both sides in storage.
    await mine.save(reopened, now: t0.add(const Duration(minutes: 2)));
    final stored = await theirs.open(locator);
    expect(stored.document.sections[idNotes]!.headline, 'My notes');
    expect(textOf(stored.document, idNotes), 'Their notes.');
  });

  test('L4: a document never stored has a copy with an empty base', () async {
    const locator = 'mem:fresh.webwork';
    final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
    final open = WebworkOpenDocument(locator: locator, document: seed());
    final medium = TomMemoryBundleMedium();
    final copies = WebworkLocalCopies(medium: medium, store: store);
    await copies.write(open);

    final name = WebworkLocalCopies.nameOf(locator);
    expect(await medium.exists('$name.base'), isFalse);
    final copy = (await copies.read(locator))!;
    expect(copy.head, isNull);
    expect(copy.base.sections, isEmpty);
    expect(textOf(copy.document, idIntro), 'Hello.');
  });

  test('L5: drop removes every file; locators lists the copies', () async {
    final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
    final medium = TomMemoryBundleMedium();
    final copies = WebworkLocalCopies(medium: medium, store: store);
    for (final locator in const ['mem:a.webwork', 'mem:b.webwork.zip']) {
      await store.create(locator, seed(), now: t0);
      final open = await store.open(locator);
      open.document.updateContent(idIntro, const {'text': 'Changed.'});
      await copies.write(open);
    }
    expect((await copies.locators()).toSet(), {
      'mem:a.webwork',
      'mem:b.webwork.zip',
    });

    await copies.drop('mem:a.webwork');
    expect(await copies.has('mem:a.webwork'), isFalse);
    final name = WebworkLocalCopies.nameOf('mem:a.webwork');
    for (final suffix in const ['.copy', '.base', '.json', '.copy.tmp']) {
      expect(await medium.exists('$name$suffix'), isFalse, reason: suffix);
    }
    expect(await copies.locators(), ['mem:b.webwork.zip']);
  });

  test('L6: a copy in a folder outlives the process that wrote it', () async {
    final root = Directory.systemTemp.createTempSync('woneb3_local_copies');
    addTearDown(() => root.deleteSync(recursive: true));
    const locator = 'mem:desk.webwork.kdbx';
    final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
    await store.create(locator, seed(), now: t0);
    final open = await store.open(locator);
    open.document.updateContent(idIntro, const {'text': secret});
    await WebworkLocalCopies(
      medium: TomDirectoryBundleMedium(root),
      store: store,
    ).write(open);

    final files = root.listSync().map((e) => e.path.split('/').last).toList();
    expect(files.where((f) => f.endsWith('.tmp')), isEmpty);
    final copy = await WebworkLocalCopies(
      medium: TomDirectoryBundleMedium(Directory(root.path)),
      store: storeOver(TomMemoryStorage(TomMemoryRemote())),
    ).read(locator);
    expect(textOf(copy!.document, idIntro), secret);
  });

  test('L7: a copy set aside is kept, not applied, until dropped', () async {
    const locator = 'mem:aside.webwork';
    final store = storeOver(TomMemoryStorage(TomMemoryRemote()));
    await store.create(locator, seed(), now: t0);
    final open = await store.open(locator);
    open.document.updateContent(idIntro, const {'text': 'Changed.'});
    final medium = TomMemoryBundleMedium();
    final copies = WebworkLocalCopies(medium: medium, store: store);
    await copies.write(open);

    await copies.setAside(locator);
    expect(await copies.has(locator), isFalse);
    expect(await copies.read(locator), isNull);
    expect(await copies.locators(), isEmpty);
    expect(await medium.listFiles(), isNotEmpty, reason: 'kept');

    await copies.dropSetAside();
    expect(await medium.listFiles(), isEmpty);
  });
}
