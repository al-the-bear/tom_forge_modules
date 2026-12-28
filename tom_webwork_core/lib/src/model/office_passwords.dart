/// The passwords of a document's protected office file sections, remembered
/// in the document (webwork 07_woneb17; WF-5 / FQ-2 (a); format spec §6.8).
///
/// Only a KDBX container holds them (P7: a secret is never written to a
/// bundle): they live in the reserved entry
/// `00000000-0000-4000-8000-000000000033`, one memory-protected field per
/// password, keyed by the file section's id. In memory each password is a
/// [TomProtectedValue], so no `String` of it is held by the model and none
/// can be logged.
///
/// The one write path is `WebworkDocument.rememberOfficePassword` (the D2
/// mutation API, with its inverse and a `officePasswordsChanged` event).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:meta/meta.dart';
import 'package:tom_crypto/protected_value.dart';

/// The remembered passwords of one office file section: the password to
/// open it, and the password to modify it (a file may have one, the other or
/// both).
@immutable
final class WebworkOfficePassword {
  const WebworkOfficePassword({this.open, this.modify});

  /// The password to open the file, or null.
  final TomProtectedValue? open;

  /// The password to modify the file, or null.
  final TomProtectedValue? modify;

  /// The password to modify when [toModify], else the password to open.
  TomProtectedValue? of({required bool toModify}) => toModify ? modify : open;

  /// These passwords with the one of [toModify]'s kind set to [password]
  /// (null forgets it).
  WebworkOfficePassword withPassword(
    TomProtectedValue? password, {
    required bool toModify,
  }) => toModify
      ? WebworkOfficePassword(open: open, modify: password)
      : WebworkOfficePassword(open: password, modify: modify);

  /// Whether neither password is remembered.
  bool get isEmpty => open == null && modify == null;

  @override
  bool operator ==(Object other) =>
      other is WebworkOfficePassword &&
      other.open == open &&
      other.modify == modify;

  @override
  int get hashCode => Object.hash(open, modify);

  /// Never the passwords: only which ones are there.
  @override
  String toString() =>
      'WebworkOfficePassword(open: ${open != null}, modify: ${modify != null})';
}

/// The remembered passwords of a document's office file sections, by the
/// file section's id. Immutable; a write makes a new one.
@immutable
final class WebworkOfficePasswords {
  WebworkOfficePasswords([
    Map<String, WebworkOfficePassword> bySection = const {},
  ]) : _bySection = Map.unmodifiable({
         for (final entry in bySection.entries)
           if (!entry.value.isEmpty) entry.key: entry.value,
       });

  /// No password remembered.
  static final empty = WebworkOfficePasswords();

  final Map<String, WebworkOfficePassword> _bySection;

  /// The passwords remembered for the file section [sectionId], or null.
  WebworkOfficePassword? operator [](String sectionId) => _bySection[sectionId];

  /// The file sections with a remembered password.
  Iterable<String> get sectionIds => _bySection.keys;

  /// Whether no password is remembered.
  bool get isEmpty => _bySection.isEmpty;

  /// How many file sections have a remembered password.
  int get length => _bySection.length;

  /// These passwords with [sectionId]'s set to [passwords] (null or empty
  /// forgets them).
  WebworkOfficePasswords withSection(
    String sectionId,
    WebworkOfficePassword? passwords,
  ) => WebworkOfficePasswords({
    ..._bySection,
    sectionId: passwords ?? const WebworkOfficePassword(),
  });

  /// Only the passwords of the file sections in [sectionIds] (a section that
  /// left the document takes its passwords with it).
  WebworkOfficePasswords only(Set<String> sectionIds) =>
      WebworkOfficePasswords({
        for (final entry in _bySection.entries)
          if (sectionIds.contains(entry.key)) entry.key: entry.value,
      });

  @override
  bool operator ==(Object other) =>
      other is WebworkOfficePasswords &&
      other._bySection.length == _bySection.length &&
      _bySection.entries.every((e) => other._bySection[e.key] == e.value);

  @override
  int get hashCode => Object.hashAllUnordered(
    _bySection.entries.map((e) => Object.hash(e.key, e.value)),
  );

  @override
  String toString() => 'WebworkOfficePasswords(${_bySection.length} sections)';
}

/// The merged passwords of two copies of a document (§8.3), section by
/// section: one side's when only it has the section's passwords or both have
/// the same; the winner's ([oursWins]) when both have different ones. The
/// base is not consulted: a sync base is a snapshot that never holds secrets,
/// so a password one side forgot comes back from the other — a password is
/// never lost to a merge.
WebworkOfficePasswords webworkMergeOfficePasswords({
  required WebworkOfficePasswords ours,
  required WebworkOfficePasswords theirs,
  required bool oursWins,
}) {
  final merged = <String, WebworkOfficePassword>{};
  for (final id in {...ours.sectionIds, ...theirs.sectionIds}) {
    final mine = ours[id];
    final other = theirs[id];
    merged[id] = mine == null
        ? other!
        : other == null
        ? mine
        : (oursWins ? mine : other);
  }
  return WebworkOfficePasswords(merged);
}

/// The office file names whose protection [webworkOfficeFileNeedsPassword]
/// recognises: OOXML and OpenDocument text, spreadsheet and presentation.
const webworkProtectableOfficeExtensions = {
  '.docx',
  '.xlsx',
  '.pptx',
  '.odt',
  '.ods',
  '.odp',
};

/// The CFB signature an encrypted OOXML file starts with (MS-OFFCRYPTO: the
/// package is wrapped in a compound file).
const _cfbSignature = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

/// Whether the office file [fileName] with [bytes] needs a password to open:
/// an OOXML file wrapped in a compound file with an `EncryptionInfo` stream
/// (MS-OFFCRYPTO), or an OpenDocument file whose manifest names encryption
/// data. Read from the bytes only, never by opening the file; a file of
/// another kind, or bytes this cannot read, answers false (the editor still
/// asks when it meets a password).
bool webworkOfficeFileNeedsPassword(String fileName, Uint8List bytes) {
  final dot = fileName.lastIndexOf('.');
  final extension = dot < 0 ? '' : fileName.substring(dot).toLowerCase();
  if (!webworkProtectableOfficeExtensions.contains(extension)) return false;
  if (extension.startsWith('.o')) return _odfIsEncrypted(bytes);
  return _ooxmlIsEncrypted(bytes);
}

bool _ooxmlIsEncrypted(Uint8List bytes) {
  if (bytes.length < _cfbSignature.length) return false;
  for (var i = 0; i < _cfbSignature.length; i++) {
    if (bytes[i] != _cfbSignature[i]) return false;
  }
  // The directory names its streams in UTF-16LE.
  final name = [
    for (final unit in 'EncryptionInfo'.codeUnits) ...[unit, 0],
  ];
  return _contains(bytes, name);
}

bool _odfIsEncrypted(Uint8List bytes) {
  try {
    final manifest = ZipDecoder()
        .decodeBytes(bytes)
        .findFile('META-INF/manifest.xml');
    final content = manifest?.content;
    if (content == null) return false;
    return utf8
        .decode(content, allowMalformed: true)
        .contains('manifest:encryption-data');
  } on Object {
    // Not a zip this can read: not recognisably protected.
    return false;
  }
}

bool _contains(Uint8List bytes, List<int> pattern) {
  outer:
  for (var i = 0; i + pattern.length <= bytes.length; i++) {
    for (var j = 0; j < pattern.length; j++) {
      if (bytes[i + j] != pattern[j]) continue outer;
    }
    return true;
  }
  return false;
}
