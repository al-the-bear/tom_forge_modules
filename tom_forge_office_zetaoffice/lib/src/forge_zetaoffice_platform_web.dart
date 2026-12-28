/// The browser's parts of the ZetaOffice route (webwork 07_woneb16, FQ-4
/// (b)): no local path and no local files; ZetaOffice from allotropia's CDN
/// in the browser's cache, the host page from the application's assets and
/// the document as blob URLs; the file's download as the fallback. The
/// desktop's are in `forge_zetaoffice_platform.dart`.
library;

import 'dart:typed_data';

import 'package:tom_file_session/tom_file_session.dart'
    show TomBinaryFiles, TomDocumentStorage;
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_office_zetaoffice/web.dart';

/// The storage of [uri] in [fileSystem], always without a local path: the
/// editor reads and writes the bytes through the file system.
TomDocumentStorage? forgeZetaOfficeStorageOf(
  TomFileSystem fileSystem,
  Uri uri,
) => TomDocumentStorage.inFileSystem(fileSystem, uri);

/// A browser has no local files: a file is always read through its file
/// system, so these are never asked.
TomBinaryFiles forgeZetaOfficeLocalFiles() => const _NoLocalFiles();

/// ZetaOffice's files: allotropia's CDN, the browser's cache.
TomZetaOfficeFiles forgeZetaOfficeFiles() => TomZetaOfficeWebFiles();

/// What serves ZetaOffice and the document: the application's assets and
/// blob URLs.
TomZetaOfficeServing forgeZetaOfficeServing() => TomZetaOfficeWebServing();

/// The file as the browser's download, the fallback when ZetaOffice fails.
const Future<void> Function(String name, Uint8List bytes)
forgeZetaOfficeDownload = zetaOfficeBrowserDownload;

class _NoLocalFiles implements TomBinaryFiles {
  const _NoLocalFiles();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('a browser has no local files');
}
