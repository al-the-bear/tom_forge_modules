/// woneprpb5 — the encrypted collaboration container (D11 §2.2, §2.3) and the
/// §4.1/§4.2 container machinery that decides which form a folder has.
///
/// The transport is a **real temp directory behind `TomLocalFileSystemStorage`**,
/// not the in-memory harness the sync tests use. `MemoryRemote` stores file
/// contents as `String` (it `utf8.decode`s every write), so it cannot carry a
/// KDBX container at all — and widening it to bytes would change what
/// `woneprp10`/`woneprp13` read back out of `remote.snapshot`. Using the real
/// backend also gives `TomLocalFileSystemStorage` its first tests, which is where
/// the "a collaboration file is not a document, so `WebworkDocumentFormat`
/// cannot classify its locator" bug surfaced.
library;
// Section references: D11

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_core_sync/tom_core_sync.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const idIntro = '7f3c9e21-2222-4a5b-8c6d-000000000002';
const idTasks = '7f3c9e21-3333-4a5b-8c6d-000000000003';

const idComment = 'c0000000-0000-4000-8000-000000000001';
const idComment2 = 'c0000000-0000-4000-8000-000000000002';
const idTodo = 'd0000000-0000-4000-8000-000000000001';
const idAppointment = 'a0000000-0000-4000-8000-000000000001';

final t0 = DateTime.utc(2026, 7, 27, 9);
final t1 = DateTime.utc(2026, 7, 27, 10);

const codec = TomCollaborationCodec();

TomComment comment({
  String id = idComment,
  String body = 'Looks good.',
  DateTime? created,
  String author = 'alexis',
}) => TomComment(id: id, created: created ?? t0, author: author, body: body);

TomAnnotatedTodo annotatedTodo({String id = idTodo}) => TomAnnotatedTodo(
  item: TomItem(
    id: id,
    headline: 'Draft the migration note',
    status: TomTodoStatus.inProgress,
    priority: TomTodoPriority.high,
    due: DateTime.utc(2026, 8, 3),
    estimate: 'PT2H',
    tags: const ['docs', 'wave1'],
    created: t0,
    author: 'alexis',
  ),
);

CalendarAppointment appointment({String id = idAppointment}) =>
    CalendarAppointment(
      id: id,
      title: 'Review call',
      start: DateTime.utc(2026, 8, 4, 14),
      end: DateTime.utc(2026, 8, 4, 15),
      location: 'Meet',
    );

/// A bucket carrying all three kinds, so the §1.5 field order is exercised
/// rather than asserted on a bucket that only ever holds one of them.
TomAnchorAnnotations fullBucket() => TomAnchorAnnotations(
  comments: [comment()],
  todos: [annotatedTodo()],
  appointments: [appointment()],
);

Credentials key(String pass) => Credentials(ProtectedValue.fromString(pass));

/// [TomLocalFileSystemStorage] with a hook that fires **inside** a commit, after
/// the caller has read the head it is committing against.
///
/// That window is the only place a compare-and-swap can actually be lost, and
/// nothing else in the test harness can reach it: two stores flushing in
/// sequence each re-read the head first, so they merge rather than race. Without
/// this, the retry loop is unreachable code that no test distinguishes from a
/// loop that gives up.
class RacingStorage extends TomStorage {
  static const _inner = TomLocalFileSystemStorage();

  /// Called before each commit is attempted; return normally to let it proceed.
  Future<void> Function(int attempt)? onCommit;

  int commits = 0;

  @override
  bool handles(String locator) => _inner.handles(locator);

  @override
  Future<List<TomStorageEntry>> list(String locator) => _inner.list(locator);

  @override
  Future<Uint8List> readBytes(String locator) => _inner.readBytes(locator);

  @override
  Future<TomBundleMedium> readBundle(String locator) =>
      _inner.readBundle(locator);

  @override
  Future<void> delete(String locator) => _inner.delete(locator);

  @override
  Future<String?> headOf(String locator) => _inner.headOf(locator);

  @override
  Future<String> commit(
    String locator,
    TomChangeset changeset, {
    String? expectedHead,
    String? message,
    TomCommitProgressSink? onProgress,
  }) async {
    // Counted before the hook, and deliberately not as `onCommit?.call(++commits)`:
    // `?.` short-circuits its own arguments, so commits made while no hook is
    // installed would not be counted and every attempt number would be off by
    // the number of setup commits.
    commits++;
    await onCommit?.call(commits);
    return _inner.commit(
      locator,
      changeset,
      expectedHead: expectedHead,
      message: message,
    );
  }
}

void main() {
  late Directory root;
  late String folder;
  const storage = TomLocalFileSystemStorage();
  const scopeless = TomAnnotationScope(names: webworkCollaborationNames, '');

  TomAnnotationScope scope() =>
      TomAnnotationScope(names: webworkCollaborationNames, folder);

  WebworkKdbxAnnotationStore store({
    Credentials? defaultKey,
    TomKdbxKeyProvider? keys,
  }) => WebworkKdbxAnnotationStore(
    storage: storage,
    scope: scope(),
    keys: keys ?? TomKdbxKeyProvider(defaultKey: defaultKey ?? key('c')),
  );

  String path(String name) => '$folder/$name';

  void write(String name, String content) =>
      File(path(name)).writeAsStringSync(content);

  setUp(() {
    root = Directory.systemTemp.createTempSync('woneprpb5');
    final notes = Directory('${root.path}/notes')..createSync(recursive: true);
    folder = notes.path;
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  // ── §4.1 discovery, §4.2 creation ────────────────────────────────────────

  group('woneprpb5 collaboration container discovery (D11 §4.1/§4.2)', () {
    test(
      'WONEPRPB5-01: a folder with no collaboration file discovers none, and '
      'reports no diagnostic [0803]',
      () async {
        final found = await tomDiscoverCollaboration(
          storage: storage,
          scope: scope(),
        );
        expect(found.exists, isFalse);
        expect(found.form, isNull);
        expect(found.locator, isNull);
        expect(found.bothPresent, isFalse);
        expect(found.warnings, isEmpty);
      },
    );

    test('WONEPRPB5-02: discovery prefers the KDBX file and warns when both '
        'exist — §4.1 never merges them [0803]', () async {
      write(webworkCollaborationNames.yaml, codec.encode(TomCollaboration()));
      write(webworkCollaborationNames.kdbx, 'not-really-kdbx');

      final found = await tomDiscoverCollaboration(
        storage: storage,
        scope: scope(),
      );
      expect(found.form, TomCollaborationForm.kdbx);
      expect(found.locator, path(webworkCollaborationNames.kdbx));
      expect(found.bothPresent, isTrue);
      expect(found.warnings, hasLength(1));
      // The finding carries both halves (woneprpc14): a sentence for a person
      // and a payload for the D3 §7 sink. The sentence names both files so a
      // reader can act; the payload says which one lost so a caller can branch
      // without matching on prose.
      expect(
        found.warnings.single.message,
        contains(webworkCollaborationNames.kdbx),
      );
      expect(
        found.warnings.single.message,
        contains(webworkCollaborationNames.yaml),
      );
      expect(found.warnings.single.fields['using'], 'kdbx');
      expect(found.warnings.single.fields['ignored'], ['yaml']);

      // The precedence *is* the enum's declaration order, so nothing else has
      // to be kept in step with it.
      expect(TomCollaborationForm.values.first, TomCollaborationForm.kdbx);
    });

    test('WONEPRPB5-03: an existing file wins over the configured form — §4.2 '
        'fixes the form at creation [0803]', () async {
      write(webworkCollaborationNames.yaml, codec.encode(TomCollaboration()));
      expect(
        (await tomCollaborationFormFor(
          storage: storage,
          scope: scope(),
          configured: TomCollaborationForm.kdbx,
        )).form,
        TomCollaborationForm.yaml,
      );
    });

    test('WONEPRPB5-04: with no file, the configured form decides; failing that '
        'a folder holding a KDBX document defaults to KDBX [0803]', () async {
      expect(
        (await tomCollaborationFormFor(
          storage: storage,
          scope: scope(),
          configured: TomCollaborationForm.kdbx,
        )).form,
        TomCollaborationForm.kdbx,
      );

      expect(
        (await tomCollaborationFormFor(storage: storage, scope: scope())).form,
        TomCollaborationForm.yaml,
      );

      write('handbook.webwork.kdbx', 'bytes');
      expect(
        (await tomCollaborationFormFor(storage: storage, scope: scope())).form,
        TomCollaborationForm.kdbx,
      );

      // …but the *setting* still outranks the inference: an encrypted document
      // is a hint about the user's habits, not an instruction.
      expect(
        (await tomCollaborationFormFor(
          storage: storage,
          scope: scope(),
          configured: TomCollaborationForm.yaml,
        )).form,
        TomCollaborationForm.yaml,
      );
    });

    test('WONEPRPB5-05: the collaboration file does not count as a KDBX '
        'document [0803]', () async {
      write(webworkCollaborationNames.kdbx, 'bytes');
      expect(
        await tomFolderHoldsEncryptedDocument(storage: storage, scope: scope()),
        isFalse,
        reason:
            'otherwise an encrypted sidecar would justify its own form, '
            'which makes the §4.2 default unfalsifiable',
      );
    });

    test('WONEPRPB5-06: a folder that does not exist yet holds nothing — the '
        'first-annotation-in-a-new-folder case [0803]', () async {
      const missing = TomAnnotationScope(
        names: webworkCollaborationNames,
        '/no/such/folder',
      );
      expect(
        await tomFolderHoldsEncryptedDocument(storage: storage, scope: missing),
        isFalse,
      );
      expect(
        (await tomDiscoverCollaboration(
          storage: storage,
          scope: missing,
        )).exists,
        isFalse,
      );
    });

    test('WONEPRPB5-07: an empty folder locator names the files at the root, '
        'not as "/collaboration.webwork.kdbx" [0803]', () {
      expect(
        TomCollaborationForm.kdbx.locatorIn(
          TomAnnotationScope('', names: webworkCollaborationNames),
        ),
        webworkCollaborationNames.kdbx,
      );
      expect(
        TomCollaborationForm.yaml.locatorIn(
          TomAnnotationScope('a/b/', names: webworkCollaborationNames),
        ),
        'a/b/${webworkCollaborationNames.yaml}',
      );
      expect(scopeless.folder, isEmpty);
      expect(TomCollaborationForm.kdbx.isEncrypted, isTrue);
      expect(TomCollaborationForm.yaml.isEncrypted, isFalse);
    });
  });

  // ── §1.5 determinism of the bucket fragment ──────────────────────────────

  group('woneprpb5 bucket fragment (D11 §1.5)', () {
    test('WONEPRPB5-08: a bucket fragment keeps the §1.5 field order and '
        'round-trips byte-identically [0803]', () {
      final fragment = codec.encodeBucket(fullBucket());

      // Not `tomEmitCanonicalFragment`: that sorts keys and would give
      // "appointments, comments, todos", which is not the §1.5 order.
      expect(
        RegExp(
          r'^(comments|todos|appointments):',
          multiLine: true,
        ).allMatches(fragment).map((m) => m.group(1)).toList(),
        ['comments', 'todos', 'appointments'],
      );

      final decoded = codec.decodeBucket(fragment);
      expect(codec.encodeBucket(decoded), fragment);
      expect(decoded.comments.single.body, 'Looks good.');
      expect(decoded.todos.single.item.headline, 'Draft the migration note');
      expect(decoded.appointments.single.title, 'Review call');
    });

    test('WONEPRPB5-09: an absent bucket and one that states nothing decode the '
        'same [0803]', () {
      // A bucket may be absent from a container for three reasons — the entry
      // was never written, its fragment is blank, or it is the empty map an
      // empty bucket encodes to. All three have to mean "nothing anchored
      // here", or a section would look annotated because of how it was stored.
      expect(codec.decodeBucket('').isEmpty, isTrue);
      expect(codec.decodeBucket('   \n').isEmpty, isTrue);
      expect(
        codec.decodeBucket(codec.encodeBucket(TomAnchorAnnotations())).isEmpty,
        isTrue,
      );
    });
  });

  // ── §2.2 the encrypted container ─────────────────────────────────────────

  group('woneprpb5 encrypted collaboration container (D11 §2.2)', () {
    test('WONEPRPB5-10: a bucket round-trips through the container '
        'byte-identically under the §1.5 contract [0803]', () async {
      final writer = store();
      await writer.load();
      expect(await writer.exists, isFalse, reason: '§4.2: creation is lazy');

      await writer.addComment(idIntro, comment());
      await writer.addTodo(idIntro, annotatedTodo());
      await writer.addAppointment(idIntro, appointment());
      await writer.addComment(idTasks, comment(id: idComment2, body: 'Ack.'));
      await writer.flush();
      expect(await writer.exists, isTrue);

      final reader = store();
      await reader.load();

      // The whole content, not just one bucket: the §1.5 encode is what the
      // plaintext form writes, so equality here is the claim that the two
      // containers hold the same document.
      expect(codec.encode(reader.state), codec.encode(writer.state));
      expect(
        codec.encodeBucket(reader.annotationsFor(idIntro)),
        codec.encodeBucket(fullBucket()),
      );
      expect(reader.annotationsFor(idTasks).comments.single.body, 'Ack.');
      await reader.dispose();
      await writer.dispose();
    });

    test('WONEPRPB5-11: one entry per bucket, entry UUID == section UUID, and '
        'the bucket type marks it [0803]', () async {
      final writer = store();
      await writer.load();
      await writer.addComment(idIntro, comment());
      await writer.addComment(idTasks, comment(id: idComment2));
      await writer.flush();

      final file = await KdbxFormat().read(
        await storage.readBytes(writer.locator),
        key('c'),
      );
      final entries = file.body.rootGroup.entries.toList();
      expect(entries, hasLength(2));
      expect(entries.map((e) => tomCanonicalFromKdbxUuid(e.uuid)).toSet(), {
        idIntro,
        idTasks,
      });
      for (final entry in entries) {
        final sectionId = tomCanonicalFromKdbxUuid(entry.uuid);
        expect(
          entry.getString(KdbxKeyCommon.TITLE)?.getText(),
          sectionId,
          reason:
              'a bucket has no headline; the UUID is what identifies it '
              'in a KDBX browser',
        );
        expect(WebworkKdbxAnnotationStore.isBucketEntry(entry), isTrue);
        expect(
          entry.getString(WebworkKdbxAnnotationStore.keyContent)?.getText(),
          codec.encodeBucket(writer.annotationsFor(sectionId)),
        );
      }

      final meta = file.body.meta.customData;
      expect(
        meta[WebworkKdbxAnnotationStore.keyCollaboration],
        TomCollaboration.formatVersion,
      );
      expect(
        meta[WebworkKdbxAnnotationStore.keyFormatVersion],
        TomCollaboration.formatVersion,
      );
      await writer.dispose();
    });

    test(
      'WONEPRPB5-12: a foreign entry is read-skipped and write-untouched — a '
      'build that cannot interpret it must not destroy it [0803]',
      () async {
        final writer = store();
        await writer.load();
        await writer.addComment(idIntro, comment());
        await writer.flush();

        // Somebody else's entry, sitting in the same container.
        final file = await KdbxFormat().read(
          await storage.readBytes(writer.locator),
          key('c'),
        );
        final foreign = KdbxEntry.create(file, file.body.rootGroup)
          ..setString(KdbxKeyCommon.TITLE, PlainValue('a password'));
        file.body.rootGroup.addEntry(foreign);
        final foreignUuid = tomCanonicalFromKdbxUuid(foreign.uuid);
        await storage.commit(
          writer.locator,
          TomChangeset.singleFile(await file.save()),
          expectedHead: await storage.headOf(writer.locator),
        );

        final second = store();
        await second.load();
        expect(second.state.buckets.keys, [idIntro]);
        await second.addComment(idTasks, comment(id: idComment2));
        await second.flush();

        final after = await KdbxFormat().read(
          await storage.readBytes(second.locator),
          key('c'),
        );
        expect(
          sectionIdsOf(after.body.rootGroup.entries).toSet(),
          contains(foreignUuid),
        );
        await writer.dispose();
        await second.dispose();
      },
    );

    test('WONEPRPB5-13: an emptied bucket goes to the recycle bin, not to a '
        'hard delete [0803]', () async {
      final writer = store();
      await writer.load();
      await writer.addComment(idIntro, comment());
      await writer.addComment(idTasks, comment(id: idComment2));
      await writer.flush();

      await writer.removeComment(idTasks, idComment2);
      await writer.flush();

      final reader = store();
      await reader.load();
      expect(reader.state.buckets.keys, [idIntro]);

      final file = await KdbxFormat().read(
        await storage.readBytes(writer.locator),
        key('c'),
      );
      expect(file.recycleBin, isNotNull);
      expect(sectionIdsOf(file.recycleBin!.entries), contains(idTasks));
      await writer.dispose();
      await reader.dispose();
    });

    test('WONEPRPB5-14: an unchanged bucket pushes no history snapshot; a '
        'changed one does [0803]', () async {
      final writer = store();
      await writer.load();
      await writer.addComment(idIntro, comment());
      await writer.addComment(idTasks, comment(id: idComment2));
      await writer.flush();

      // Touch only one section; the other's entry must not be rewritten.
      await writer.addComment(idIntro, comment(id: idComment2, body: 'More.'));
      await writer.flush();

      final file = await KdbxFormat().read(
        await storage.readBytes(writer.locator),
        key('c'),
      );
      final byId = {
        for (final e in file.body.rootGroup.entries)
          tomCanonicalFromKdbxUuid(e.uuid): e,
      };
      expect(
        byId[idIntro]!.history,
        hasLength(1),
        reason: 'the bucket changed once, so it has one prior version',
      );
      expect(
        byId[idTasks]!.history,
        isEmpty,
        reason:
            'writing an untouched entry would push a snapshot of a '
            'version identical to the current one',
      );

      // The snapshot is the *previous* content, which is what makes it useful.
      expect(bucketOf(byId[idIntro]!.history.single).comments, hasLength(1));
      await writer.dispose();
    });
  });

  // ── §2.3 per-file keys (P8) ──────────────────────────────────────────────

  group('woneprpb5 collaboration keys (D11 §2.3, P8)', () {
    test('WONEPRPB5-15: a wrong key prompts rather than throwing a KDBX '
        'exception, and a per-file override then opens it [0803]', () async {
      final writer = store(defaultKey: key('the-real-key'));
      await writer.load();
      await writer.addComment(idIntro, comment());
      await writer.flush();

      final wrong = store(defaultKey: key('not-the-key'));
      await expectLater(
        wrong.load(),
        throwsA(
          isA<TomKeyRequiredException>().having(
            (e) => e.toString(),
            'message',
            contains('default key was rejected'),
          ),
        ),
      );

      // The prompt's answer is a per-file override — which is the whole point
      // of P8: the collaboration file may use a key no other file uses.
      final keys = TomKdbxKeyProvider(defaultKey: key('not-the-key'));
      keys.setKeyFor(wrong.locator, key('the-real-key'));
      final prompted = store(keys: keys);
      await prompted.load();
      expect(prompted.annotationsFor(idIntro).comments, hasLength(1));
      await writer.dispose();
      await prompted.dispose();
    });

    test('WONEPRPB5-16: with no key configured, creation prompts instead of '
        'writing an unencrypted file [0803]', () async {
      final none = WebworkKdbxAnnotationStore(
        storage: storage,
        scope: scope(),
        keys: TomKdbxKeyProvider(),
      );
      await none.load();
      await none.addComment(idIntro, comment());
      await expectLater(none.flush(), throwsA(isA<TomKeyRequiredException>()));

      // A failed flush leaves the section dirty, so the write is retryable
      // once the key arrives.
      expect(none.hasPendingWrites, isTrue);
      expect(File(none.locator).existsSync(), isFalse);
      await none.dispose();
    });

    test(
      'WONEPRPB5-17: a KDBX file without the collaboration marker is refused '
      'rather than read as buckets [0803]',
      () async {
        // Somebody else's password database, sitting under the canonical name.
        final foreign = KdbxFormat().create(key('c'), 'passwords');
        final entry = KdbxEntry.create(foreign, foreign.body.rootGroup)
          ..setString(KdbxKeyCommon.TITLE, PlainValue('bank'));
        foreign.body.rootGroup.addEntry(entry);
        File(
          path(webworkCollaborationNames.kdbx),
        ).writeAsBytesSync(await foreign.save());

        await expectLater(
          store().load(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(WebworkKdbxAnnotationStore.keyCollaboration),
            ),
          ),
        );
      },
    );
  });

  // ── §7.2 merge ───────────────────────────────────────────────────────────

  group('woneprpb5 collaboration merge (D11 §7.2)', () {
    test(
      'WONEPRPB5-18: two devices adding to the same bucket union rather than '
      'one winning — merge is not KDBX-native [0803]',
      () async {
        final seed = store();
        await seed.load();
        await seed.addComment(idIntro, comment(body: 'Seed.'));
        await seed.flush();

        final a = store();
        final b = store();
        await a.load();
        await b.load();

        await a.addComment(idIntro, comment(id: idComment2, body: 'From A.'));
        await b.addTodo(idIntro, annotatedTodo());
        await a.flush();
        await b.flush();

        final reader = store();
        await reader.load();
        final bucket = reader.annotationsFor(idIntro);
        expect(
          bucket.comments.map((c) => c.body).toSet(),
          {'Seed.', 'From A.'},
          reason:
              'KdbxFile.merge reconciles at entry granularity, which here '
              'is the whole bucket — A\'s comment would have been lost',
        );
        expect(bucket.todos, hasLength(1));

        await seed.dispose();
        await a.dispose();
        await b.dispose();
        await reader.dispose();
      },
    );

    test('WONEPRPB5-19: a compare-and-swap lost inside the commit window is '
        'retried, and the retry merges [0803]', () async {
      final racing = RacingStorage();
      final racer = WebworkKdbxAnnotationStore(
        storage: racing,
        scope: scope(),
        keys: TomKdbxKeyProvider(defaultKey: key('c')),
      );
      await racer.load();
      await racer.addComment(idIntro, comment(body: 'Seed.'));
      await racer.flush();

      // Land somebody else's commit *after* the racer has read the head it is
      // about to commit against — the one window a re-read before the flush
      // cannot close.
      racing.onCommit = (attempt) async {
        if (attempt != 2) return;
        final interloper = store();
        await interloper.load();
        await interloper.addComment(
          idIntro,
          comment(id: idComment2, body: 'Interloper.'),
        );
        await interloper.flush();
        await interloper.dispose();
      };

      await racer.addTodo(idIntro, annotatedTodo());
      await racer.flush();

      expect(racing.commits, 3, reason: 'seed, the losing attempt, the retry');

      final reader = store();
      await reader.load();
      expect(
        reader.annotationsFor(idIntro).comments.map((c) => c.body).toSet(),
        {'Seed.', 'Interloper.'},
      );
      expect(reader.annotationsFor(idIntro).todos, hasLength(1));
      await racer.dispose();
      await reader.dispose();
    });

    test(
      'WONEPRPB5-20: a backend that rejects every commit gives up instead of '
      'spinning [0803]',
      () async {
        final racing = RacingStorage();
        final racer = WebworkKdbxAnnotationStore(
          storage: racing,
          scope: scope(),
          keys: TomKdbxKeyProvider(defaultKey: key('c')),
        );
        await racer.load();
        await racer.addComment(idIntro, comment());

        racing.onCommit = (_) async => throw TomCasConflictException(
          racer.locator,
          expectedHead: null,
          actualHead: 'somebody-else',
        );

        await expectLater(
          racer.flush(),
          throwsA(isA<TomCasConflictException>()),
        );
        expect(racing.commits, WebworkKdbxAnnotationStore.maxCommitAttempts);
        expect(
          racer.hasPendingWrites,
          isTrue,
          reason: 'a failed flush stays retryable',
        );
        await racer.dispose();
      },
    );
  });

  // ── §4.2 explicit conversion ─────────────────────────────────────────────

  group('woneprpb5 container conversion (D11 §4.2)', () {
    Future<TomCollaborationForm> convert(
      TomCollaborationForm target, {
      Credentials? credentials,
    }) => webworkConvertCollaborationContainer(
      storage: storage,
      scope: scope(),
      target: target,
      keys: TomKdbxKeyProvider(defaultKey: credentials ?? key('c')),
    );

    test('WONEPRPB5-21: yaml → kdbx carries the content across unchanged and '
        'removes the source [0803]', () async {
      final content = TomCollaboration(
        buckets: {
          idIntro: fullBucket(),
          idTasks: TomAnchorAnnotations(comments: [comment(id: idComment2)]),
        },
      );
      write(webworkCollaborationNames.yaml, codec.encode(content));

      expect(
        await convert(TomCollaborationForm.kdbx),
        TomCollaborationForm.kdbx,
      );

      expect(File(path(webworkCollaborationNames.yaml)).existsSync(), isFalse);
      final reader = store();
      await reader.load();
      expect(codec.encode(reader.state), codec.encode(content));
      await reader.dispose();
    });

    test('WONEPRPB5-22: yaml → kdbx turns whole-file history into per-entry '
        'history, oldest first [0803]', () async {
      final past = TomCollaboration(
        buckets: {
          idIntro: TomAnchorAnnotations(comments: [comment(body: 'v1.')]),
        },
      );
      final current = TomCollaboration(
        buckets: {
          idIntro: TomAnchorAnnotations(
            comments: [
              comment(body: 'v2.'),
              comment(id: idComment2),
            ],
          ),
        },
      );
      final historyDir = Directory(
        '$folder/${TomCollaborationNames.historyDir}',
      )..createSync(recursive: true);
      File(
        '${historyDir.path}/'
        '${tomHistoryStamp(t0)}.webwork.yaml',
      ).writeAsStringSync(codec.encode(past));
      write(webworkCollaborationNames.yaml, codec.encode(current));

      await convert(TomCollaborationForm.kdbx);

      final file = await KdbxFormat().read(
        await storage.readBytes(path(webworkCollaborationNames.kdbx)),
        key('c'),
      );
      final entry = file.body.rootGroup.entries.singleWhere(
        (e) => tomCanonicalFromKdbxUuid(e.uuid) == idIntro,
      );
      expect(entry.history, hasLength(1));
      expect(bucketOf(entry.history.single).comments.single.body, 'v1.');
      expect(bucketOf(entry).comments, hasLength(2));
    });

    test('WONEPRPB5-23: kdbx → yaml carries the content across and writes the '
        'per-entry history back into .history/ [0803]', () async {
      final writer = store();
      await writer.load();
      await writer.addComment(idIntro, comment(body: 'v1.'));
      await writer.flush();
      await writer.addComment(idIntro, comment(id: idComment2, body: 'v2.'));
      await writer.flush();
      await writer.dispose();

      expect(
        await convert(TomCollaborationForm.yaml),
        TomCollaborationForm.yaml,
      );

      expect(File(path(webworkCollaborationNames.kdbx)).existsSync(), isFalse);
      final text = File(
        path(webworkCollaborationNames.yaml),
      ).readAsStringSync();
      expect(codec.decode(text).buckets[idIntro]!.comments, hasLength(2));

      final snapshots = Directory(
        '$folder/${TomCollaborationNames.historyDir}',
      ).listSync().whereType<File>().toList();
      expect(snapshots, hasLength(1));
      expect(
        codec
            .decode(snapshots.single.readAsStringSync())
            .buckets[idIntro]!
            .comments,
        hasLength(1),
      );
    });

    test(
      'WONEPRPB5-24: conversion refuses rather than guessing when both files '
      'exist or neither does [0803]',
      () async {
        await expectLater(
          convert(TomCollaborationForm.kdbx),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('has none'),
            ),
          ),
        );

        write(webworkCollaborationNames.yaml, codec.encode(TomCollaboration()));
        write(webworkCollaborationNames.kdbx, 'bytes');
        await expectLater(
          convert(TomCollaborationForm.yaml),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('both'),
            ),
          ),
        );
      },
    );

    test(
      'WONEPRPB5-25: converting to the form already in place changes nothing '
      '[0803]',
      () async {
        final content = codec.encode(
          TomCollaboration(
            buckets: {
              idIntro: TomAnchorAnnotations(comments: [comment()]),
            },
          ),
        );
        write(webworkCollaborationNames.yaml, content);
        expect(
          await convert(TomCollaborationForm.yaml),
          TomCollaborationForm.yaml,
        );
        expect(
          File(path(webworkCollaborationNames.yaml)).readAsStringSync(),
          content,
        );
      },
    );

    test('WONEPRPB5-26: yaml → kdbx with no key configured prompts rather than '
        'discarding the plaintext file [0803]', () async {
      write(webworkCollaborationNames.yaml, codec.encode(TomCollaboration()));
      await expectLater(
        webworkConvertCollaborationContainer(
          storage: storage,
          scope: scope(),
          target: TomCollaborationForm.kdbx,
          keys: TomKdbxKeyProvider(),
        ),
        throwsA(isA<TomKeyRequiredException>()),
      );
      expect(
        File(path(webworkCollaborationNames.yaml)).existsSync(),
        isTrue,
        reason: 'the source is removed only after the target is committed',
      );
    });
  });

  // ── The local backend the rest of this file stands on ────────────────────

  group('woneprpb5 local backend, non-document locators (D3 §2.3)', () {
    test('WONEPRPB5-27: a locator that is not a document classifies from the '
        'filesystem, not from its suffix [0803]', () async {
      write(webworkCollaborationNames.yaml, 'x: 1\n');

      // Every one of these threw `FormatException` while the backend derived
      // "file or directory?" from `WebworkDocumentFormat`, which only knows
      // document suffixes.
      expect(
        await storage.headOf(path(webworkCollaborationNames.yaml)),
        isNotNull,
      );
      expect(await storage.headOf(folder), isNotNull);
      expect(await storage.headOf(path('nothing-here')), isNull);
      expect(
        (await storage.list(folder)).map((e) => e.name),
        contains(webworkCollaborationNames.yaml),
      );

      await storage.delete(path(webworkCollaborationNames.yaml));
      expect(File(path(webworkCollaborationNames.yaml)).existsSync(), isFalse);
      expect(
        Directory(folder).existsSync(),
        isTrue,
        reason: 'deleting a file must not take its folder with it',
      );
    });

    test('WONEPRPB5-28: a directory head changes when any member changes, so '
        'CAS still sees a concurrent write [0803]', () async {
      write('a.txt', 'one');
      final before = await storage.headOf(folder);
      write('b.txt', 'two');
      expect(await storage.headOf(folder), isNot(before));

      // Opaque, and only ever compared — but a `-` prefix would mean the token
      // is being rendered as a signed value, which is a bug either way.
      expect(before, isNot(startsWith('-')));
    });

    test('WONEPRPB5-29: a single-file commit is head-guarded [0803]', () async {
      final bytes = Uint8List.fromList(utf8.encode('hello'));
      final locator = path('note.txt');
      final head = await storage.commit(
        locator,
        TomChangeset.singleFile(bytes),
        expectedHead: null,
      );
      expect(File(locator).readAsStringSync(), 'hello');
      await expectLater(
        storage.commit(
          locator,
          TomChangeset.singleFile(bytes),
          expectedHead: null,
        ),
        throwsA(isA<TomCasConflictException>()),
      );
      expect(
        await storage.commit(
          locator,
          TomChangeset.singleFile(Uint8List.fromList(utf8.encode('bye'))),
          expectedHead: head,
        ),
        isNot(head),
      );
      expect(File(locator).readAsStringSync(), 'bye');
    });
  });
}

/// The section ids of [entries], in iteration order.
Iterable<String> sectionIdsOf(Iterable<KdbxEntry> entries) =>
    entries.map((e) => tomCanonicalFromKdbxUuid(e.uuid));

/// The bucket an entry carries — read through the same codec the store uses,
/// so a test cannot pass because it decoded the fragment more leniently than
/// production does.
TomAnchorAnnotations bucketOf(KdbxEntry entry) => codec.decodeBucket(
  entry.getString(WebworkKdbxAnnotationStore.keyContent)?.getText() ?? '',
);
