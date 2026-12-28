/// The browser's parts of the pdf.js editor (webwork 07_woneb16): no local
/// path and no local files, no login name, and pdf.js from the
/// application's own assets with the document as a blob URL
/// (`TomPdfJsContent.platform()`, only the `components` mode). The desktop's
/// are in `forge_pdfjs_platform.dart`.
library;

import 'package:tom_file_session/tom_file_session.dart'
    show TomBinaryFiles, TomDocumentStorage;
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart' show TomPdfJsContent;

/// A browser has no content server: the type admits only null.
typedef ForgePdfJsServer = Never;

/// The storage of [uri] in [fileSystem], always without a local path: the
/// editor reads and writes the bytes through the file system.
TomDocumentStorage? forgePdfJsStorageOf(TomFileSystem fileSystem, Uri uri) =>
    TomDocumentStorage.inFileSystem(fileSystem, uri);

/// A browser has no local files: a file is always read through its file
/// system, so these are never asked.
TomBinaryFiles forgePdfJsLocalFiles() => const _NoLocalFiles();

/// No login name in a browser.
String? forgePdfJsLoginName() => null;

/// The last segment of [path].
String forgePdfJsBaseName(String path) => path.split('/').last;

/// pdf.js from the application's assets, the document as a blob URL.
TomPdfJsContent forgePdfJsContent(ForgePdfJsServer? server) =>
    TomPdfJsContent.platform();

class _NoLocalFiles implements TomBinaryFiles {
  const _NoLocalFiles();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('a browser has no local files');
}
