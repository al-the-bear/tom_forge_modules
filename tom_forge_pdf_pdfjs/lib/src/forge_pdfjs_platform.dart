/// The desktop's parts of the pdf.js editor (`dart:io`): the storage hook
/// with a local path, the file access for files with one, the login name for
/// new annotations, the content served by the local content server. The
/// browser's are in `forge_pdfjs_platform_web.dart`.
library;

import 'dart:io';

import 'package:tom_file_session/io.dart'
    show TomBinaryFileAccess, TomLocalContentServer, tomDocumentStorageOf;
import 'package:tom_file_session/tom_file_session.dart'
    show TomBinaryFiles, TomDocumentStorage;
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_pdf_pdfjs/io.dart' show TomPdfJsServedContent;
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart' show TomPdfJsContent;

/// The content server the editor's pages are served by.
typedef ForgePdfJsServer = TomLocalContentServer;

/// The storage of [uri] in [fileSystem]: with its local path when the file
/// system is a local one.
TomDocumentStorage? forgePdfJsStorageOf(TomFileSystem fileSystem, Uri uri) =>
    tomDocumentStorageOf(fileSystem, uri);

/// The file access for files with a local path.
TomBinaryFiles forgePdfJsLocalFiles() => const TomBinaryFileAccess();

/// The user's login name, or null.
String? forgePdfJsLoginName() =>
    Platform.environment['USER'] ?? Platform.environment['USERNAME'];

/// The last segment of [path].
String forgePdfJsBaseName(String path) =>
    path.split(Platform.pathSeparator).last;

/// Where the page gets pdf.js and the document: [server]'s site.
TomPdfJsContent forgePdfJsContent(ForgePdfJsServer? server) =>
    TomPdfJsServedContent(server: server);
