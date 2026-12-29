/// The files the kit's editors open in Webwork (webwork 07_woneb11; the
/// office and PDF route's storage hook, WF-2): the **file sections** of the
/// open documents (D1 §7.13 — an office file or a PDF a document holds) as a
/// `TomFileSystem`, and the kit's file system that joins it with the
/// application's others.
///
/// A file section lives in a document on whatever storage tier the document
/// is on (a local folder, GitHub, a git server), so an editor saving through
/// [WebworkSectionFileSystem] writes the section (one undoable step,
/// `webworkReplaceFileBytes`) and the document's explicit Save takes it to
/// its tier. An editor that needs a local path (LibreOffice) works on a
/// working copy of its own; a file of a local file system mounted in
/// [WebworkJoinedFileSystem] keeps its path ([WebworkJoinedFileSystem.mountOf]
/// tells a storage hook which mount holds it).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../shell/app_state.dart';

/// The URI scheme of a file section.
const webworkFileSectionScheme = 'webwork-file';

/// The file sections of [app]'s open documents as files:
/// `webwork-file:/<locator>/<section id>/<file name>`, the locator
/// percent-encoded as one segment.
class WebworkSectionFileSystem extends TomFileSystemBase {
  WebworkSectionFileSystem(this.app)
    : super(Uri.parse('$webworkFileSectionScheme:/'));

  final WebworkAppState app;

  /// The URI of the file section [sectionId] of the open document [locator].
  Uri uriOfSection(String locator, String sectionId) {
    final section = app.workspace.documents[locator]?.sections[sectionId];
    return Uri(
      scheme: webworkFileSectionScheme,
      pathSegments: ['', locator, sectionId, _fileNameOf(section)],
    );
  }

  /// The name of [section]'s file: its headline, else `file` with its type's
  /// extension.
  static String _fileNameOf(WebworkSection? section) =>
      section == null || section.headline.isEmpty
      ? 'file${webworkExtensionOf(section?.typeName ?? '') ?? ''}'
      : section.headline;

  /// The path of [uri]: `<locator>/<section id>/<file name>`, the locator
  /// percent-encoded as one segment, so the path names the file again
  /// through [uriOf] (a locator holds `/`, `github:owner/repo/a.webwork`);
  /// null outside this file system.
  @override
  String? pathOf(Uri uri) {
    final segments = _segmentsOf(uri);
    if (segments == null) return null;
    if (segments.isEmpty) return '';
    return [Uri.encodeComponent(segments.first), ...segments.skip(1)].join('/');
  }

  /// The URI of [path] as [pathOf] writes it.
  @override
  Uri uriOf(String path) {
    final segments = [
      for (final s in path.split('/'))
        if (s.isNotEmpty) s,
    ];
    if (segments.isEmpty) return root;
    return Uri(
      scheme: webworkFileSectionScheme,
      pathSegments: [
        '',
        Uri.decodeComponent(segments.first),
        ...segments.skip(1),
      ],
    );
  }

  /// [uri]'s path segments (the locator decoded), or null outside this file
  /// system.
  List<String>? _segmentsOf(Uri uri) {
    final target = absolute(uri);
    if (target.scheme != webworkFileSectionScheme) return null;
    return [
      for (final s in target.pathSegments)
        if (s.isNotEmpty) s,
    ];
  }

  /// The open document and file section whose folder [segments] are in (the
  /// locator and section id first), or null.
  ({String locator, WebworkDocument document, WebworkSection section})?
  _folderOf(List<String>? segments) {
    if (segments == null || segments.length < 2) return null;
    final locator = segments[0];
    final document = app.workspace.documents[locator];
    final section = document?.sections[segments[1]];
    if (document == null || section == null) return null;
    try {
      if (webworkFileBody(section) == null) return null;
    } on FormatException {
      return null;
    }
    return (locator: locator, document: document, section: section);
  }

  /// The document and file section [uri] names — the section's folder and
  /// its own file name ([uriOfSection]) — or null.
  ({String locator, WebworkDocument document, WebworkSection section})?
  sectionOf(Uri uri) {
    final segments = _segmentsOf(uri);
    final found = _folderOf(segments);
    if (found == null || segments!.length != 3) return null;
    return segments[2] == _fileNameOf(found.section) ? found : null;
  }

  /// Files beside a file section, by URI: an editor's temporary save target
  /// (`.<name>.tom-save-<n>`) or a copy it keeps. They live in memory for the
  /// session, never in the document; renaming one onto the section's own
  /// file writes the section.
  final Map<String, ({Uint8List bytes, DateTime modified})> _scratch = {};

  /// Whether [uri] is a file in a file section's folder that is not the
  /// section's own file.
  bool _isScratch(Uri uri) {
    final segments = _segmentsOf(uri);
    return segments != null &&
        segments.length == 3 &&
        _folderOf(segments) != null &&
        sectionOf(uri) == null;
  }

  /// Whether [uri] is a file section's folder.
  bool _isFolder(Uri uri) {
    final segments = _segmentsOf(uri);
    return segments != null &&
        segments.length == 2 &&
        _folderOf(segments) != null;
  }

  String _keyOf(Uri uri) => absolute(uri).toString();

  Future<Uint8List> _bytesOf(WebworkDocument document, WebworkSection s) async {
    final body = webworkFileBody(s)!;
    final bytes =
        body.bytes ?? await document.assets.assets[body.assetId]?.bytes();
    if (bytes == null) {
      throw TomFileSystemException(
        'the file of "${s.headline}" is missing',
        Uri(path: s.id),
      );
    }
    return bytes;
  }

  TomFileRevision _revisionOf(WebworkSection s, Uint8List bytes) =>
      TomFileRevision.of(bytes, s.updated);

  @override
  Future<TomFileContent> read(Uri uri) async {
    final scratch = _scratch[_keyOf(uri)];
    if (scratch != null) {
      return TomFileContent(
        scratch.bytes,
        TomFileRevision.of(scratch.bytes, scratch.modified),
      );
    }
    final found = sectionOf(uri);
    if (found == null) {
      throw TomFileSystemException('no file section', uri);
    }
    final bytes = await _bytesOf(found.document, found.section);
    return TomFileContent(bytes, _revisionOf(found.section, bytes));
  }

  @override
  Future<String?> readSlice(
    Uri uri, {
    required int maxBytes,
    required bool fromEnd,
  }) async {
    final bytes = (await read(uri)).bytes;
    final slice = bytes.length <= maxBytes
        ? bytes
        : fromEnd
        ? bytes.sublist(bytes.length - maxBytes)
        : bytes.sublist(0, maxBytes);
    return utf8.decode(slice, allowMalformed: true);
  }

  /// Writes [bytes] into the file section, refused with a
  /// [TomFileConflict] when it is no longer [expected], and with a
  /// [TomFileSystemException] when its document is read-only; a file beside
  /// the section is kept in memory.
  @override
  Future<TomFileRevision> write(
    Uri uri,
    Uint8List bytes, {
    TomFileRevision? expected,
  }) async {
    if (_isScratch(uri)) {
      final modified = DateTime.now().toUtc();
      _scratch[_keyOf(uri)] = (
        bytes: Uint8List.fromList(bytes),
        modified: modified,
      );
      return TomFileRevision.of(bytes, modified);
    }
    final found = sectionOf(uri);
    if (found == null) {
      throw TomFileSystemException('no file section', uri);
    }
    if (app.isReadOnly(found.locator)) {
      throw TomFileSystemException('the document is read-only', uri);
    }
    final current = await _bytesOf(found.document, found.section);
    final revision = _revisionOf(found.section, current);
    if (expected != null && expected != revision) {
      throw TomFileConflict(absolute(uri), revision);
    }
    webworkReplaceFileBytes(
      found.section,
      bytes,
      ceiling: app.objectCeilingFor(found.document),
    );
    final written = found.document.sections[found.section.id]!;
    emitChange(uri, TomFileChangeType.modified);
    return _revisionOf(written, bytes);
  }

  @override
  Future<TomFileEntry?> stat(Uri uri) async {
    final target = absolute(uri);
    final segments = _segmentsOf(target);
    final folder = _folderOf(segments);
    if (folder != null && segments!.length == 2) {
      return TomFileEntry(
        name: nameOf(target),
        path: pathOf(target) ?? '',
        uri: target,
        kind: TomFileEntryKind.directory,
        modified: folder.section.updated,
      );
    }
    final scratch = _scratch[_keyOf(target)];
    if (scratch != null) {
      return TomFileEntry(
        name: nameOf(target),
        path: pathOf(target) ?? '',
        uri: target,
        kind: TomFileEntryKind.file,
        size: scratch.bytes.length,
        modified: scratch.modified,
      );
    }
    final found = sectionOf(target);
    if (found == null) return null;
    final bytes = await _bytesOf(found.document, found.section);
    return TomFileEntry(
      name: nameOf(target),
      path: pathOf(target) ?? '',
      uri: target,
      kind: TomFileEntryKind.file,
      size: bytes.length,
      modified: found.section.updated,
    );
  }

  @override
  Future<bool> exists(Uri uri) async =>
      sectionOf(uri) != null ||
      _scratch.containsKey(_keyOf(uri)) ||
      _isFolder(uri);

  /// A file section's folder lists the section's file and the files kept
  /// beside it; nothing else is listed.
  @override
  Future<List<TomFileEntry>> list(Uri directory) async {
    final segments = _segmentsOf(directory);
    final found = _folderOf(segments);
    if (found == null || segments!.length != 2) return const [];
    final own = uriOfSection(found.locator, found.section.id);
    final prefix = _keyOf(own).substring(0, _keyOf(own).lastIndexOf('/') + 1);
    final entries = <TomFileEntry>[(await stat(own))!];
    for (final key in _scratch.keys) {
      if (key.startsWith(prefix) &&
          !key.substring(prefix.length).contains('/')) {
        entries.add((await stat(Uri.parse(key)))!);
      }
    }
    return entries;
  }

  /// Creates an empty file beside a file section; a file section itself is
  /// made in its document.
  @override
  Future<void> create(Uri uri, {bool directory = false}) async {
    if (directory || !_isScratch(uri)) {
      throw UnsupportedError('a file section is made in its document');
    }
    _scratch.putIfAbsent(
      _keyOf(uri),
      () => (bytes: Uint8List(0), modified: DateTime.now().toUtc()),
    );
  }

  /// Moves a file kept beside a file section: onto the section's own file it
  /// writes the section, beside it it keeps the bytes under the new name. A
  /// file section is renamed in its document.
  @override
  Future<void> rename(Uri from, Uri to) async {
    final scratch = _scratch[_keyOf(from)];
    if (scratch == null || (sectionOf(to) == null && !_isScratch(to))) {
      throw UnsupportedError('a file section is renamed in its document');
    }
    await write(to, scratch.bytes);
    _scratch.remove(_keyOf(from));
  }

  @override
  Future<bool> trash(Uri uri) async => false;

  /// Deletes a file kept beside a file section; a file section is deleted in
  /// its document.
  @override
  Future<void> delete(Uri uri) async {
    if (_scratch.remove(_keyOf(uri)) != null) return;
    if (_isScratch(uri)) return;
    throw UnsupportedError('a file section is deleted in its document');
  }

  @override
  Stream<TomFileChange>? watch({bool Function(String path)? descend}) => null;
}

/// The kit's file system: [mounts], each answering for the URIs it holds
/// (by `pathOf`); of several that hold one, the one with the longest root (a
/// Workspace root's tree before a file system rooted at `/`), the first of
/// equal ones. Its root is the first mount's.
class WebworkJoinedFileSystem implements TomFileSystem {
  WebworkJoinedFileSystem(List<TomFileSystem> mounts)
    : assert(mounts.isNotEmpty),
      _owned = List.unmodifiable(mounts);

  /// The file systems it was made with; [dispose] disposes them.
  final List<TomFileSystem> _owned;

  /// The file systems mounted since ([mount]), whose owners dispose them.
  final List<TomFileSystem> _mounted = [];

  /// Every mount: those it was made with, then those mounted since.
  List<TomFileSystem> get mounts => List.unmodifiable([..._owned, ..._mounted]);

  /// The file systems [mount]ed since it was made, in order.
  List<TomFileSystem> get mounted => List.unmodifiable(_mounted);

  /// Mounts [fileSystem] (a Workspace root's tree): its files open in the
  /// kit's editors on its own terms (a local one on its path). Mounting one
  /// already mounted changes nothing; its owner keeps it and disposes it.
  void mount(TomFileSystem fileSystem) {
    if (mounts.contains(fileSystem)) return;
    _mounted.add(fileSystem);
  }

  /// Takes back a file system [mount]ed before.
  @visibleForTesting
  void unmount(TomFileSystem fileSystem) => _mounted.remove(fileSystem);

  /// The most specific mount holding [uri], or null.
  TomFileSystem? mountOf(Uri uri) {
    TomFileSystem? found;
    for (final mount in mounts) {
      if (mount.pathOf(uri) == null) continue;
      if (found == null || mount.root.path.length > found.root.path.length) {
        found = mount;
      }
    }
    return found;
  }

  TomFileSystem _of(Uri uri) =>
      mountOf(uri) ??
      (throw TomFileSystemException('no file system holds it', uri));

  @override
  Uri get root => mounts.first.root;

  @override
  Uri uriOf(String path) => mounts.first.uriOf(path);

  @override
  String? pathOf(Uri uri) => mountOf(uri)?.pathOf(uri);

  @override
  Future<List<TomFileEntry>> list(Uri directory) =>
      _of(directory).list(directory);

  @override
  Future<TomFileEntry?> stat(Uri uri) async => mountOf(uri)?.stat(uri);

  @override
  Future<TomFileContent> read(Uri uri) => _of(uri).read(uri);

  @override
  Future<String> readText(Uri uri) => _of(uri).readText(uri);

  @override
  Future<String?> readSlice(
    Uri uri, {
    required int maxBytes,
    required bool fromEnd,
  }) => _of(uri).readSlice(uri, maxBytes: maxBytes, fromEnd: fromEnd);

  @override
  Future<TomFileRevision> write(
    Uri uri,
    Uint8List bytes, {
    TomFileRevision? expected,
  }) => _of(uri).write(uri, bytes, expected: expected);

  @override
  Future<TomFileRevision> writeText(
    Uri uri,
    String text, {
    TomFileRevision? expected,
  }) => _of(uri).writeText(uri, text, expected: expected);

  @override
  Future<void> create(Uri uri, {bool directory = false}) =>
      _of(uri).create(uri, directory: directory);

  @override
  Future<void> rename(Uri from, Uri to) => _of(from).rename(from, to);

  @override
  Future<bool> trash(Uri uri) => _of(uri).trash(uri);

  @override
  Future<void> delete(Uri uri) => _of(uri).delete(uri);

  @override
  Future<bool> exists(Uri uri) async =>
      await mountOf(uri)?.exists(uri) ?? false;

  /// Watching is a mount's own: the joined system watches nothing.
  @override
  Stream<TomFileChange>? watch({bool Function(String path)? descend}) => null;

  @override
  Future<void> save(Uri uri) => _of(uri).save(uri);

  @override
  Stream<TomFileChangeEvent> get onDidChange => _merged((m) => m.onDidChange);

  @override
  Stream<Uri> get onDidSave => _merged((m) => m.onDidSave);

  @override
  Stream<TomWillSaveEvent> get onWillSave => _merged((m) => m.onWillSave);

  Stream<T> _merged<T>(Stream<T> Function(TomFileSystem mount) of) {
    late final StreamController<T> controller;
    final subscriptions = <StreamSubscription<T>>[];
    controller = StreamController<T>.broadcast(
      sync: true,
      onListen: () {
        for (final mount in mounts) {
          subscriptions.add(of(mount).listen(controller.add));
        }
      },
      onCancel: () {
        for (final s in subscriptions) {
          unawaited(s.cancel());
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> dispose() async {
    for (final mount in _owned) {
      await mount.dispose();
    }
    _mounted.clear();
  }
}
