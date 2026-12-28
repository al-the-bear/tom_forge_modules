/// The desktop's parts of the ZetaOffice route (`dart:io`): the storage hook
/// with a local path, the file access for files with one, ZetaOffice's files
/// in the machine's cache, the content server that serves them. The
/// browser's are in `forge_zetaoffice_platform_web.dart`.
library;

import 'dart:typed_data';

import 'package:tom_file_session/io.dart'
    show TomBinaryFileAccess, tomDocumentStorageOf;
import 'package:tom_file_session/tom_file_session.dart'
    show TomBinaryFiles, TomDocumentStorage;
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart';

/// The storage of [uri] in [fileSystem]: with its local path when the file
/// system is a local one.
TomDocumentStorage? forgeZetaOfficeStorageOf(
  TomFileSystem fileSystem,
  Uri uri,
) => tomDocumentStorageOf(fileSystem, uri);

/// The file access for files with a local path.
TomBinaryFiles forgeZetaOfficeLocalFiles() => const TomBinaryFileAccess();

/// ZetaOffice's files: the machine's cache.
TomZetaOfficeFiles forgeZetaOfficeFiles() => TomZetaOfficeCache();

/// What serves ZetaOffice and the document: a local content server.
TomZetaOfficeServing forgeZetaOfficeServing() => TomZetaOfficeServer();

/// A desktop offers no download of the file: it is on the machine already.
const Future<void> Function(String name, Uint8List bytes)?
forgeZetaOfficeDownload = null;
