import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

/// The key of a `.webwork.kdbx` document, asked for when it is opened; null
/// when the user cancels.
typedef ForgeSectionDocumentKey = Future<Credentials?> Function(Uri uri);

/// Opening a document was cancelled: the user gave no key.
class ForgeSectionDocumentCancelled implements Exception {
  const ForgeSectionDocumentCancelled(this.uri);

  final Uri uri;

  @override
  String toString() => 'ForgeSectionDocumentCancelled: no key for $uri';
}

/// A single-section document opened from an application's file system — a
/// `.webwork` folder, a `.webwork.zip` or a `.webwork.kdbx` file whose root
/// holds exactly one section (`tom_document_format`'s
/// [TomSingleSectionDocument]) — and saved back into the same container.
///
/// An adapter's editor reads [body] in the canonical form of its body type
/// and hands its new body to [save]; everything else the container holds
/// (the history, the other entries of a KDBX file, the manifest's other
/// entries) is kept by the format.
class ForgeSectionDocument {
  ForgeSectionDocument._(this.fileSystem, this._file, this._single);

  /// Opens the single-section document at [uri] in [fileSystem]; a KDBX
  /// document with the key [keyFor] answers. Answers null when the document
  /// is readable but not a single-section document.
  ///
  /// Throws [ForgeSectionDocumentCancelled] when no key was given, a
  /// `KdbxInvalidKeyException` for a wrong one, and a
  /// [TomDocumentFormatException] for a container the format refuses.
  static Future<ForgeSectionDocument?> open(
    TomFileSystem fileSystem,
    Uri uri, {
    ForgeSectionDocumentKey? keyFor,
    TomDocumentFiles files = const TomDocumentFiles(),
    TomKdbxDocumentFiles? kdbxFiles,
  }) async {
    final TomDocumentFile file;
    if (TomDocumentForm.of(uri) == TomDocumentForm.kdbx) {
      final key = await keyFor?.call(uri);
      if (key == null) throw ForgeSectionDocumentCancelled(uri);
      file = await (kdbxFiles ?? TomKdbxDocumentFiles()).read(
        fileSystem,
        uri,
        key,
      );
    } else {
      file = await files.read(fileSystem, uri);
    }
    final single = TomSingleSectionDocument.of(file.parts);
    if (single == null) return null;
    return ForgeSectionDocument._(fileSystem, file, single)
      .._files = files
      .._kdbxFiles = kdbxFiles;
  }

  /// The file system the document is read from and saved to.
  final TomFileSystem fileSystem;

  TomDocumentFile _file;
  TomSingleSectionDocument _single;
  TomDocumentFiles _files = const TomDocumentFiles();
  TomKdbxDocumentFiles? _kdbxFiles;

  /// Where the document is.
  Uri get uri => _file.uri;

  /// Its form: folder, ZIP or KDBX.
  TomDocumentForm get form => _file.form;

  /// The document's title (its root's headline).
  String get title => _single.title;

  /// The section's id.
  String get sectionId => _single.sectionId;

  /// The section's body type: the kind an editor is chosen by.
  String get bodyType => _single.bodyType;

  /// The section's body as last read or saved: a mapping for a vendor type,
  /// null when it has none.
  Object? get body => _single.body;

  /// The section's `children` as last read or saved: reference slots and the
  /// light items at home in it (a board's cards), each a plain mapping.
  List<Object?> get children => _single.children;

  /// Writes [body] as the section's body — and [children] as its children,
  /// when given — into the document's container (stamping the section's
  /// `updated`), and makes them the ones read. A container changed since it
  /// was read is refused (`TomFileConflict`).
  Future<void> save(
    Object? body, {
    List<Object?>? children,
    DateTime? now,
  }) async {
    final next = _single.withBody(body, children: children, now: now);
    final file = _file;
    final TomDocumentFile written;
    if (file is TomKdbxDocumentFile) {
      written = await (_kdbxFiles ??= TomKdbxDocumentFiles()).write(
        fileSystem,
        file,
        next.parts,
      );
    } else {
      written = await _files.write(fileSystem, file, next.parts, now: now);
    }
    _file = written;
    _single = TomSingleSectionDocument.of(written.parts)!;
  }
}
