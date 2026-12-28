/// 07_woneb17 — an office file's password remembered in its KDBX Webwork
/// document (WF-5 / FQ-2 (a); format spec §6.8):
///
/// - OP-1: `rememberOfficePassword` is one mutation with its inverse and an
///   `officePasswordsChanged` event naming the file section; an unknown
///   section is refused;
/// - OP-2: the KDBX store keeps them on the reserved entry …0033, protected,
///   one field per password keyed by the section id, never a section; a
///   section that left the document takes its passwords with it;
/// - OP-3: a YAML bundle never holds them — the save warns that they were not
///   kept, and nothing in the bundle's files carries the password;
/// - OP-4: a merge keeps every section's passwords, the winner's where both
///   sides differ;
/// - OP-5: a clone carries them; the passwords are never in a `toString`;
/// - OP-6: which office files need a password, read from their bytes.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:test/test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

import 'support/texts.dart';

const _root = '17000000-0000-4000-9000-000000000001';
const _budget = '17000000-0000-4000-9000-000000000002';
const _letter = '17000000-0000-4000-9000-000000000003';

WebworkDocument _document() {
  final doc = WebworkDocument(rootId: _root)
    ..attachSection(
      WebworkSection(
        id: _root,
        headline: 'Plans',
        type: WebworkBodyKind.container,
        children: [
          WebworkChild(ref: WebworkRef(sectionId: _budget)),
          WebworkChild(ref: WebworkRef(sectionId: _letter)),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: _budget,
        headline: 'Budget',
        type: WebworkBodyKind.richtext,
        content: {'text': 'stands in for an office file section'},
      ),
    )
    ..attachSection(
      WebworkSection(
        id: _letter,
        headline: 'Letter',
        type: WebworkBodyKind.richtext,
        content: {'text': 'stands in for an office file section'},
      ),
    );
  return doc;
}

TomProtectedValue _pw(String text) => TomProtectedValue.of(text);

Credentials get _credentials => Credentials(ProtectedValue.fromString('pw'));

class _Recorder implements WebworkMutationRecorder {
  final List<WebworkMutation> recorded = [];

  @override
  void record(WebworkMutation mutation) => recorded.add(mutation);

  @override
  void recordStoreEdit(WebworkStoreEdit edit) {}

  @override
  void recordAnnotation(TomAnnotationEdit edit) =>
      throw UnsupportedError('no annotation is recorded in this test');

  @override
  Future<T> group<T>(ForgeText label, Future<T> Function() body) => body();
}

KdbxEntry? _entry(KdbxFile file) {
  for (final e in file.body.rootGroup.entries) {
    if (tomCanonicalFromKdbxUuid(e.uuid) ==
        WebworkKdbxStore.officePasswordsEntryUuid) {
      return e;
    }
  }
  return null;
}

Future<WebworkDocument> _reload(KdbxFile file) async {
  final store = WebworkKdbxStore();
  return store.read(
    await store.load(await store.saveBytes(file), _credentials),
  );
}

void main() {
  setUpAll(installCoreTexts);

  group('OP-1 the one write path', () {
    test('OP-1a: remembering is one mutation with an inverse and an event '
        '[1228]', () {
      final doc = _document();
      final recorder = _Recorder();
      doc.recorder = recorder;
      final events = <WebworkChangeEvent>[];
      doc.changes.listen(events.add);

      doc.rememberOfficePassword(_budget, _pw('open-me'), toModify: false);
      doc.rememberOfficePassword(_budget, _pw('edit-me'), toModify: true);

      expect(doc.officePasswords[_budget]!.open, _pw('open-me'));
      expect(doc.officePasswords[_budget]!.modify, _pw('edit-me'));
      expect(doc.dirty, isTrue);
      expect(recorder.recorded, hasLength(2));
      expect(events.map((e) => e.kind), [
        WebworkChangeKind.officePasswordsChanged,
        WebworkChangeKind.officePasswordsChanged,
      ]);
      expect(events.first.sectionId, _budget);
      expect(events.first.origin, WebworkChangeOrigin.user);

      recorder.recorded.last.undo(doc);
      expect(doc.officePasswords[_budget]!.modify, isNull);
      expect(doc.officePasswords[_budget]!.open, _pw('open-me'));
      expect(events.last.origin, WebworkChangeOrigin.undo);
      recorder.recorded.first.undo(doc);
      expect(doc.officePasswords.isEmpty, isTrue);
    });

    test('OP-1b: a replaced password replaces; null forgets [1228]', () {
      final doc = _document();
      doc.rememberOfficePassword(_budget, _pw('old'), toModify: false);
      doc.rememberOfficePassword(_budget, _pw('new'), toModify: false);
      expect(doc.officePasswords[_budget]!.open, _pw('new'));
      doc.rememberOfficePassword(_budget, null, toModify: false);
      expect(doc.officePasswords[_budget], isNull);
    });

    test('OP-1c: an unknown section is refused [1228]', () {
      final doc = _document();
      expect(
        () => doc.rememberOfficePassword(
          'no-such-section',
          _pw('x'),
          toModify: false,
        ),
        throwsArgumentError,
      );
      expect(doc.officePasswords.isEmpty, isTrue);
    });
  });

  group('OP-2 the KDBX store', () {
    test('OP-2a: the reserved entry keeps them protected and they come back '
        '[1228]', () async {
      final doc = _document()
        ..rememberOfficePassword(_budget, _pw('open-me'), toModify: false)
        ..rememberOfficePassword(_letter, _pw('edit-me'), toModify: true);
      final store = WebworkKdbxStore();
      final file = store.create(doc, _credentials);

      final entry = _entry(file)!;
      expect(
        entry.getString(KdbxKey('webwork.type'))?.getText(),
        WebworkKdbxStore.officePasswordsEntryType,
      );
      expect(
        entry.getString(KdbxKeyCommon.TITLE)?.getText(),
        WebworkKdbxStore.officePasswordsEntryTitle,
      );
      final open = entry.getString(KdbxKey('open:$_budget'))!;
      expect(open, isA<ProtectedValue>());
      expect(open.getText(), 'open-me');
      expect(entry.getString(KdbxKey('modify:$_letter'))!.getText(), 'edit-me');

      final reloaded = await _reload(file);
      expect(reloaded.officePasswords, doc.officePasswords);
      expect(
        reloaded.sections.keys,
        unorderedEquals([_root, _budget, _letter]),
      );
      expect(reloaded.dirty, isFalse, reason: 'loading is no edit');
    });

    test('OP-2b: no password writes no entry; forgetting the last removes it '
        '[1228]', () async {
      final store = WebworkKdbxStore();
      expect(_entry(store.create(_document(), _credentials)), isNull);

      final doc = _document()
        ..rememberOfficePassword(_budget, _pw('x'), toModify: false);
      final file = store.create(doc, _credentials);
      expect(_entry(file), isNotNull);
      final reloaded = await _reload(file);
      reloaded.rememberOfficePassword(_budget, null, toModify: false);
      store.writeInto(reloaded, file);
      expect(_entry(file), isNull);
    });

    test('OP-2c: a section that left the document takes its passwords with '
        'it [1228]', () async {
      final store = WebworkKdbxStore();
      final doc = _document()
        ..rememberOfficePassword(_budget, _pw('a'), toModify: false)
        ..rememberOfficePassword(_letter, _pw('b'), toModify: false);
      final file = store.create(doc, _credentials);
      final reloaded = await _reload(file);
      reloaded.deleteSection(_letter);
      store.writeInto(reloaded, file);
      final entry = _entry(file)!;
      expect(entry.getString(KdbxKey('open:$_letter')), isNull);
      expect(entry.getString(KdbxKey('open:$_budget'))!.getText(), 'a');
    });
  });

  group('OP-3 never in a YAML bundle', () {
    test(
      'OP-3a: the bundle save warns and writes no password [1228]',
      () async {
        final doc = _document()
          ..rememberOfficePassword(
            _budget,
            _pw('open-me-secret'),
            toModify: false,
          );
        final dir = Directory.systemTemp.createTempSync('woneb17_bundle');
        addTearDown(() => dir.deleteSync(recursive: true));

        final result = await const WebworkBundleStore().save(
          doc,
          TomDirectoryBundleMedium(dir),
        );
        expect(
          result.warnings,
          contains(contains('1 remembered office file password was not kept')),
        );
        for (final file in dir.listSync(recursive: true).whereType<File>()) {
          expect(
            file.readAsStringSync(),
            isNot(contains('open-me-secret')),
            reason: file.path,
          );
        }
        final reloaded = await const WebworkBundleStore().load(
          TomDirectoryBundleMedium(dir),
        );
        expect(reloaded.officePasswords.isEmpty, isTrue);
      },
    );

    test('OP-3b: the stripped copy carries none [1228]', () {
      final doc = _document()
        ..rememberOfficePassword(_budget, _pw('a'), toModify: false)
        ..rememberOfficePassword(_letter, _pw('b'), toModify: true);
      final strip = webworkStripPasswordSections(doc);
      expect(strip.document.officePasswords.isEmpty, isTrue);
      expect(
        strip.warnings,
        contains(contains('2 remembered office file passwords were not kept')),
      );
    });
  });

  group('OP-4 merge', () {
    test('OP-4a: each side\'s passwords are kept, the winner\'s where both '
        'differ [1228]', () {
      final base = _document();
      final ours = _document()
        ..rememberOfficePassword(_budget, _pw('ours'), toModify: false);
      final theirs = _document()
        ..rememberOfficePassword(_budget, _pw('theirs'), toModify: false)
        ..rememberOfficePassword(_letter, _pw('only-theirs'), toModify: true);

      final merged = webworkMergeDocuments(ours, theirs, base: base).merged;
      expect(merged.officePasswords[_letter]!.modify, _pw('only-theirs'));
      final winner = ours.version >= theirs.version ? 'ours' : 'theirs';
      expect(merged.officePasswords[_budget]!.open, _pw(winner));
    });

    test('OP-4b: the merge function per section [1228]', () {
      final a = WebworkOfficePasswords({
        _budget: WebworkOfficePassword(open: _pw('a')),
      });
      final b = WebworkOfficePasswords({
        _budget: WebworkOfficePassword(open: _pw('b')),
        _letter: WebworkOfficePassword(modify: _pw('c')),
      });
      final oursWin = webworkMergeOfficePasswords(
        ours: a,
        theirs: b,
        oursWins: true,
      );
      expect(oursWin[_budget]!.open, _pw('a'));
      expect(oursWin[_letter]!.modify, _pw('c'));
      final theirsWin = webworkMergeOfficePasswords(
        ours: a,
        theirs: b,
        oursWins: false,
      );
      expect(theirsWin[_budget]!.open, _pw('b'));
    });
  });

  group('OP-5 clone and logging', () {
    test('OP-5a: a clone carries them [1228]', () {
      final doc = _document()
        ..rememberOfficePassword(_budget, _pw('a'), toModify: false);
      expect(doc.clone().officePasswords, doc.officePasswords);
    });

    test('OP-5b: no toString shows a password [1228]', () {
      final passwords = WebworkOfficePasswords({
        _budget: WebworkOfficePassword(open: _pw('hunter2')),
      });
      expect(passwords.toString(), isNot(contains('hunter2')));
      expect(passwords[_budget].toString(), isNot(contains('hunter2')));
    });
  });

  group('OP-6 which office files need a password', () {
    Uint8List odf({required bool encrypted}) {
      final manifest = encrypted
          ? '<manifest:file-entry><manifest:encryption-data/></manifest:file-entry>'
          : '<manifest:file-entry/>';
      final archive = Archive()
        ..add(ArchiveFile.bytes('mimetype', utf8.encode('x')))
        ..add(
          ArchiveFile.bytes('META-INF/manifest.xml', utf8.encode(manifest)),
        );
      return Uint8List.fromList(ZipEncoder().encode(archive));
    }

    Uint8List cfb({required bool encryptionInfo}) => Uint8List.fromList([
      0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, //
      ...List.filled(32, 0),
      for (final unit
          in (encryptionInfo ? 'EncryptionInfo' : 'WordDocument')
              .codeUnits) ...[unit, 0],
    ]);

    test('OP-6a: an encrypted OpenDocument file needs one; a plain one not '
        '[1228]', () {
      expect(
        webworkOfficeFileNeedsPassword('a.odt', odf(encrypted: true)),
        isTrue,
      );
      expect(
        webworkOfficeFileNeedsPassword('a.ODS', odf(encrypted: true)),
        isTrue,
      );
      expect(
        webworkOfficeFileNeedsPassword('a.odt', odf(encrypted: false)),
        isFalse,
      );
    });

    test('OP-6b: an encrypted OOXML file needs one; a plain zip or another '
        'compound file not [1228]', () {
      expect(
        webworkOfficeFileNeedsPassword('a.docx', cfb(encryptionInfo: true)),
        isTrue,
      );
      expect(
        webworkOfficeFileNeedsPassword('a.docx', cfb(encryptionInfo: false)),
        isFalse,
      );
      expect(
        webworkOfficeFileNeedsPassword('a.xlsx', odf(encrypted: false)),
        isFalse,
      );
    });

    test(
      'OP-6c: another kind of file, or unreadable bytes, does not [1228]',
      () {
        expect(
          webworkOfficeFileNeedsPassword('a.pdf', cfb(encryptionInfo: true)),
          isFalse,
        );
        expect(
          webworkOfficeFileNeedsPassword(
            'a.odt',
            Uint8List.fromList([1, 2, 3]),
          ),
          isFalse,
        );
      },
    );
  });
}
