// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'md_review_text.dart';

/// What a write answered: the document's new text, or why it was refused.
class MdBrowserWrite {
  /// The write took: the document reads [text] now.
  const MdBrowserWrite.written(String this.text)
    : refusal = null,
      detail = null;

  /// The write was refused for [refusal] ([detail]: the store's words).
  const MdBrowserWrite.refused(MdEditRefusal this.refusal, {this.detail})
    : text = null;

  /// The new text, or null when refused.
  final String? text;

  /// Why it was refused, or null.
  final MdEditRefusal? refusal;

  /// The store's account of a refusal, or null.
  final String? detail;

  /// Whether the write took.
  bool get ok => text != null;
}

/// Where the MD Browser reads and writes its documents: the host's store.
/// Webwork and Tom Forge each supply theirs (a file session, the host's
/// mutation API). Every change the component makes is one guarded line edit
/// ([MdLineEdit]): the store writes it only while the lines still hold what
/// the component showed, so a file changed elsewhere is never overwritten.
abstract interface class MdBrowserStore {
  /// The text of the document at [path].
  Future<String> read(String path);

  /// Applies [edit] to the document at [path] when its lines still hold
  /// `edit.expected`; answers the new text, or the refusal.
  Future<MdBrowserWrite> applyLineEdit(String path, MdLineEdit edit);
}

/// A store over a host's plain read and write of whole texts: the guard is
/// checked here, on the text read just before the write ([applyMdLineEdit],
/// the VS Code extension's rule: a CRLF file keeps its line endings).
class MdBrowserTextStore implements MdBrowserStore {
  /// A store reading with [reader] and writing with [writer].
  MdBrowserTextStore({required this.reader, required this.writer});

  /// Reads a document's text.
  final Future<String> Function(String path) reader;

  /// Writes a document's text.
  final Future<void> Function(String path, String text) writer;

  @override
  Future<String> read(String path) => reader(path);

  @override
  Future<MdBrowserWrite> applyLineEdit(String path, MdLineEdit edit) async {
    final result = applyMdLineEdit(await reader(path), edit);
    final text = result.text;
    if (text == null) return MdBrowserWrite.refused(result.refusal!);
    await writer(path, text);
    return MdBrowserWrite.written(text);
  }
}

/// An in-memory store of documents by path (examples and tests).
class MdBrowserMemoryStore extends MdBrowserTextStore {
  /// A store holding [files].
  factory MdBrowserMemoryStore([Map<String, String>? files]) {
    final held = files ?? <String, String>{};
    return MdBrowserMemoryStore._(held);
  }

  MdBrowserMemoryStore._(this.files)
    : super(
        reader: (path) async =>
            files[path] ?? (throw StateError('no document $path')),
        writer: (path, text) async => files[path] = text,
      );

  /// The documents by path.
  final Map<String, String> files;
}
