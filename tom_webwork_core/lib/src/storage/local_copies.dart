/// The device-local copies of documents with unsaved changes (D4 §4.3, D3
/// §1.1 as amended): what the autosave writes so that unsaved work survives
/// a restart, a crash or an app the operating system ended, and what an open
/// applies again.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_basics/utilities.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_core_sync/tom_core_sync.dart';

import '../model/document.dart';
import '../store/merge.dart';
import 'document_format.dart';
import 'document_store.dart';

/// The folder the local copies are kept in on a device with a file system:
/// beside the device file (`device.webwork.yaml`), outside the cache.
const webworkLocalCopiesFolder = 'local-copies';

/// The IndexedDB store the local copies are kept in, in the browser.
const webworkLocalCopiesBrowserStore = 'webwork.localCopies';

/// One document's local copy as it was read back: the working state
/// ([document]) and what it was made on top of ([base], [head]).
class WebworkLocalCopy {
  const WebworkLocalCopy({
    required this.locator,
    required this.document,
    required this.base,
    required this.head,
    required this.writtenAt,
  });

  /// The document's own locator.
  final String locator;

  /// The working state with its unsaved changes.
  final WebworkDocument document;

  /// What the working state was made on top of: the stored state the copy's
  /// changes are measured against in a merge.
  final WebworkDocument base;

  /// The stored revision [base] is, or null for a document never stored.
  final String? head;

  /// When the copy was written.
  final DateTime writtenAt;
}

/// The local copies of one device, on a [medium] outside the cache: the
/// app-support directory beside `device.webwork.yaml` on the desktop
/// (`local-copies/`), IndexedDB in the browser.
///
/// A copy is the document in its own container form, written by the
/// document's own codec ([WebworkDocumentStore.codecFor]) — **encrypted as
/// the document is**: a `.webwork.kdbx` document's copy is a KDBX container
/// under the document's own key, a plaintext one is plaintext (a folder
/// bundle as a ZIP of the same bundle; a plaintext copy, like every plaintext
/// write, holds no password section). Beside it the stored state it was made
/// on top of (the base, the same form) and a small record (`locator`, `head`,
/// `writtenAt`). Each is named by a hash of the locator.
///
/// The copy is written from a clone of the working document: serializing
/// marks a document clean and bumps its version, and neither may happen to
/// the document the user is editing.
class WebworkLocalCopies {
  WebworkLocalCopies({required this.medium, required this.store});

  /// Where the copies are kept.
  final TomBundleMedium medium;

  /// The codecs the copies are written and read with, and the key provider
  /// behind the KDBX one.
  final WebworkDocumentStore store;

  static const _copySuffix = '.copy';
  static const _baseSuffix = '.base';
  static const _recordSuffix = '.json';
  static const _asideSuffix = '.aside';

  /// The name [locator]'s files are kept under.
  static String nameOf(String locator) => tomSha256Hex(utf8.encode(locator));

  /// The locator a copy of [locator] is written as: a folder bundle as a ZIP
  /// of the same bundle, every other format as itself.
  static String _copyLocatorOf(String locator) {
    final trimmed = locator.endsWith('/')
        ? locator.substring(0, locator.length - 1)
        : locator;
    return WebworkDocumentFormat.fromLocator(trimmed) ==
            WebworkDocumentFormat.folderBundle
        ? '$trimmed.zip'
        : trimmed;
  }

  /// Writes [open]'s working state as its local copy, with the stored state
  /// it is made on top of. The base is written again only when the stored
  /// revision moved since the last write.
  Future<void> write(WebworkOpenDocument open, {DateTime? now}) async {
    final name = nameOf(open.locator);
    final record = await _record(name);
    final writtenAt = (now ?? DateTime.now()).toUtc();
    await _writeAtomically(
      '$name$_copySuffix',
      await _serialize(open.locator, open.document.clone(), now: writtenAt),
    );
    // A document never stored has an empty base: nothing to write, and an
    // empty base is what reading it back gives.
    if (open.base.sections.isEmpty) {
      if (await medium.exists('$name$_baseSuffix')) {
        await medium.delete('$name$_baseSuffix');
      }
    } else if (record == null ||
        record['head'] != open.head ||
        !await medium.exists('$name$_baseSuffix')) {
      await _writeAtomically(
        '$name$_baseSuffix',
        await _serialize(open.locator, open.base.clone(), now: writtenAt),
      );
    }
    await _writeAtomically(
      '$name$_recordSuffix',
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'locator': open.locator,
            'head': open.head,
            'writtenAt': writtenAt.toIso8601String(),
          }),
        ),
      ),
    );
  }

  /// Whether [locator] has a local copy.
  Future<bool> has(String locator) =>
      medium.exists('${nameOf(locator)}$_recordSuffix');

  /// [locator]'s local copy, or null when it has none. Reading an encrypted
  /// copy needs the document's key ([TomKeyRequiredException] otherwise),
  /// as opening the document does.
  Future<WebworkLocalCopy?> read(String locator) async {
    final name = nameOf(locator);
    final record = await _record(name);
    if (record == null || !await medium.exists('$name$_copySuffix')) {
      return null;
    }
    final copyLocator = _copyLocatorOf(locator);
    final document = await _deserialize(
      copyLocator,
      await medium.readBytes('$name$_copySuffix'),
    );
    final base = await medium.exists('$name$_baseSuffix')
        ? await _deserialize(
            copyLocator,
            await medium.readBytes('$name$_baseSuffix'),
          )
        : WebworkDocument(rootId: document.rootId);
    return WebworkLocalCopy(
      locator: locator,
      document: document,
      base: base,
      head: record['head'] as String?,
      writtenAt:
          DateTime.tryParse(record['writtenAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  /// Drops [locator]'s local copy: after a successful save, a Discard or
  /// Start fresh, and never otherwise.
  Future<void> drop(String locator) async {
    final name = nameOf(locator);
    for (final suffix in const [_recordSuffix, _copySuffix, _baseSuffix]) {
      if (await medium.exists('$name$suffix')) {
        await medium.delete('$name$suffix');
      }
    }
  }

  /// Sets [locator]'s local copy aside, kept but no longer applied: what
  /// happens to a copy that cannot be read (damaged, or written under a key
  /// another app has since changed). It stays until Start fresh
  /// ([dropSetAside]); a new copy of the document can be written meanwhile.
  Future<void> setAside(String locator) async {
    final name = nameOf(locator);
    for (final suffix in const [_recordSuffix, _copySuffix, _baseSuffix]) {
      if (await medium.exists('$name$suffix')) {
        await medium.move('$name$suffix', '$name$suffix$_asideSuffix');
      }
    }
  }

  /// Removes every copy set aside ([setAside]): Start fresh.
  Future<void> dropSetAside() async {
    for (final path in await medium.listFiles()) {
      if (path.endsWith(_asideSuffix)) await medium.delete(path);
    }
  }

  /// The locators that have a local copy, in no particular order.
  Future<List<String>> locators() async => [
    for (final path in await medium.listFiles())
      if (path.endsWith(_recordSuffix))
        if (await _readRecord(path) case {'locator': final String locator})
          locator,
  ];

  /// Applies [locator]'s local copy to [open], the document as its storage
  /// holds it now: the copy's changes are three-way merged in (D1 §8.3)
  /// against the state the copy was made on top of, so remote work saved
  /// since is kept and what both changed is settled as a sync merge settles
  /// it, with conflict records. The document is left unsaved; the copy stays
  /// until the document is saved. Answers the merge's conflicts, or null when
  /// [locator] has no copy.
  Future<List<TomSyncConflict>?> applyTo(WebworkOpenDocument open) async {
    final copy = await read(open.locator);
    if (copy == null) return null;
    final result = webworkMergeInto(
      open.document,
      copy.document,
      base: copy.head == open.head ? open.base : copy.base,
      locator: open.locator,
    );
    return result.conflicts;
  }

  Future<Uint8List> _serialize(
    String locator,
    WebworkDocument document, {
    required DateTime now,
  }) async {
    final copyLocator = _copyLocatorOf(locator);
    final scratch = TomMediumFileStorage(
      medium: TomMemoryBundleMedium(),
      prefix: '',
    );
    final change = await store
        .codecFor(copyLocator)
        .serialize(scratch, copyLocator, document, now: now);
    return change.changeset.writes[TomChangeset.containerPath]!;
  }

  Future<WebworkDocument> _deserialize(
    String copyLocator,
    Uint8List bytes,
  ) async {
    final medium = TomMemoryBundleMedium();
    await medium.writeBytes(copyLocator, bytes);
    return store
        .codecFor(copyLocator)
        .read(TomMediumFileStorage(medium: medium, prefix: ''), copyLocator);
  }

  /// Writes [bytes] to [path] through a temporary file, so a crash mid-write
  /// leaves the previous copy rather than half of the new one.
  Future<void> _writeAtomically(String path, Uint8List bytes) async {
    final temporary = '$path.tmp';
    await medium.writeBytes(temporary, bytes);
    await medium.move(temporary, path);
  }

  Future<Map<String, Object?>?> _record(String name) =>
      _readRecord('$name$_recordSuffix');

  Future<Map<String, Object?>?> _readRecord(String path) async {
    if (!await medium.exists(path)) return null;
    try {
      final value = jsonDecode(utf8.decode(await medium.readBytes(path)));
      return value is Map ? value.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }
}
