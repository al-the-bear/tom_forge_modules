/// A file as an item (format spec §7.13, D2 §2.5): a dropped or added file
/// becomes a section whose `body_type` is the file's MIME type and whose body
/// is the file; an attachment reads that body back.
library;

// Section references: D1

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../yaml/section_codec.dart';
import 'document.dart';
import 'mutation.dart' show WebworkSectionEdit;
import 'ref.dart';
import 'section.dart';
import 'user_message.dart';

/// The MIME type of a file named [fileName], by its extension;
/// `application/octet-stream` for one this table does not know.
///
/// A small table rather than a dependency: the type is stored as `body_type`
/// and only chooses an editor, so an unknown extension costs nothing but the
/// attachment view, which shows any type.
String webworkMimeTypeOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  return _mimeByExtension[extension] ?? 'application/octet-stream';
}

const _mimeByExtension = {
  'md': 'text/markdown',
  'markdown': 'text/markdown',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'html': 'text/html',
  'htm': 'text/html',
  'css': 'text/css',
  'xml': 'text/xml',
  'json': 'application/json',
  'yaml': 'application/yaml',
  'yml': 'application/yaml',
  'pdf': 'application/pdf',
  'zip': 'application/zip',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'bmp': 'image/bmp',
  'webp': 'image/webp',
  'svg': 'image/svg+xml',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'odt': 'application/vnd.oasis.opendocument.text',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'odp': 'application/vnd.oasis.opendocument.presentation',
};

/// The file extension a body of [mimeType] is saved with: the first one the
/// table names for it, else none.
String? webworkExtensionOf(String mimeType) {
  for (final entry in _mimeByExtension.entries) {
    if (entry.value == mimeType) return entry.key;
  }
  return null;
}

/// Adds [bytes], the file [fileName], to [document] as a section of its own
/// MIME type ([mimeType], else [webworkMimeTypeOf]) — one undo step (format
/// spec §7.13).
///
/// The section's headline is the file name. A `text/*` file is held as its
/// text (UTF-8, `\n` line endings, §3.6). Any other file is held as base64 of
/// the exact bytes up to [assetThreshold] bytes, and above it in the
/// document's asset store, the body naming it as `{asset: <id>}` (§7.13), so
/// the fragment stays small and identical files are stored once.
/// `text/markdown` becomes an `md` section, a type Webwork does not know a
/// foreign one, kept byte for byte. It is put into [parentId] at [index] (the
/// end when null); without a parent it is attached unslotted.
///
/// [ceiling] is the document's per-object ceiling (D21 §4.3): an asset above
/// it is refused with [TomObjectTooLargeException] before anything changes.
/// The asset itself is not part of the undo step — undoing the add leaves it
/// unreferenced, and the next save retires it into the history area (§5.6).
///
/// [id] is the new section's id; [now] its stamps; [author] its author.
WebworkSection webworkAddFileSection(
  WebworkDocument document, {
  required String id,
  required String fileName,
  required Uint8List bytes,
  String? mimeType,
  String? parentId,
  int? index,
  String? author,
  DateTime? now,
  ForgeText label = const WebworkCoreText('undo.addFileText.label'),
  TomObjectCeiling ceiling = const TomObjectCeiling(
    configured: tomDefaultObjectCeilingBytes,
  ),
  int assetThreshold = webworkFileAssetThresholdBytes,
}) {
  final type = (mimeType ?? webworkMimeTypeOf(fileName)).toLowerCase();
  final stamp = TomItem.encodeDateOrTime((now ?? DateTime.now()).toUtc());
  final Object body;
  if (webworkFileBecomesAsset(type, bytes.length, threshold: assetThreshold)) {
    final asset = document.assets.ingest(
      bytes,
      mime: type,
      ceiling: ceiling,
      // Named inside tom_core_storage's refusal, which words the rest.
      what: '"$fileName"',
    );
    body = {'asset': asset.id};
  } else if (WebworkBodyTypes.isText(type)) {
    body = utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n');
  } else {
    body = base64.encode(bytes);
  }
  const codec = WebworkSectionCodec();
  final section = codec.decode(
    codec.emit({
      'id': id,
      'item_types': const <String>[],
      'title': fileName,
      'created': stamp,
      'updated': stamp,
      'author': ?author,
      'body_type': type,
      'body': body,
    }),
  );
  document.runGroup(label, () {
    document.attachSection(section, label: label);
    if (parentId != null) {
      document.insertChild(
        parentId,
        index,
        WebworkRef(sectionId: id),
        label: label,
      );
    }
  });
  return document.sections[id]!;
}

/// Replaces the bytes of the file section [section] (§7.13) with [bytes] as
/// one undoable write (`WebworkDocument.updateFileContent`), stored as
/// [webworkAddFileSection] stores a new file: a type that is not text above
/// [assetThreshold] in the asset store, text as text, anything else as
/// base64. Everything else of the section stays. Null when [section] is no
/// file section or already holds those bytes.
///
/// [ceiling] is the document's per-object ceiling (D21 §4.3): an asset above
/// it is refused with [TomObjectTooLargeException] before anything changes.
/// A previous asset left unreferenced is retired by the next save (§5.6).
WebworkSectionEdit? webworkReplaceFileBytes(
  WebworkSection section,
  Uint8List bytes, {
  DateTime? now,
  ForgeText label = const WebworkCoreText('undo.replaceFileText.label'),
  TomObjectCeiling ceiling = const TomObjectCeiling(
    configured: tomDefaultObjectCeilingBytes,
  ),
  int assetThreshold = webworkFileAssetThresholdBytes,
}) {
  final document = section.document;
  if (document == null || !section.isOpaque) return null;
  final current = webworkFileBody(section);
  if (current == null) return null;
  if (current.bytes case final held? when _sameBytes(held, bytes)) return null;
  final type = current.mimeType.toLowerCase();
  final Object body;
  if (webworkFileBecomesAsset(type, bytes.length, threshold: assetThreshold)) {
    final asset = document.assets.ingest(
      bytes,
      mime: type,
      ceiling: ceiling,
      what: '"${section.headline}"',
    );
    // Content-addressed: the same bytes are the same asset.
    if (asset.id == current.assetId) return null;
    body = {'asset': asset.id};
  } else if (WebworkBodyTypes.isText(type)) {
    body = utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n');
  } else {
    body = base64.encode(bytes);
  }
  const codec = WebworkSectionCodec();
  final map = codec.toMap(section)
    ..['body'] = body
    ..['updated'] = TomItem.encodeDateOrTime((now ?? DateTime.now()).toUtc());
  final replaced = codec.decode(codec.emit(map));
  return document.updateFileContent(section.id, replaced.content, label: label);
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The size above which [webworkAddFileSection] stores a file that is not
/// text in the asset store rather than as base64 in the fragment: 1 MiB
/// (§7.13).
const webworkFileAssetThresholdBytes = 1024 * 1024;

/// Whether [webworkAddFileSection] stores a file of [mimeType] with [length]
/// bytes in the asset store: a type that is not text, above [threshold].
bool webworkFileBecomesAsset(
  String mimeType,
  int length, {
  int threshold = webworkFileAssetThresholdBytes,
}) => !WebworkBodyTypes.isText(mimeType.toLowerCase()) && length > threshold;

/// The asset id a foreign section's `{asset}` body names (§7.13), or null —
/// for a section that is not foreign, or whose body is the bytes themselves.
/// Cheap enough for the live set a save computes: it reads the fragment
/// only for a foreign section, which is the only kind that holds one.
String? webworkFileAssetId(WebworkSection section) {
  if (!section.isOpaque) return null;
  final body = const WebworkSectionCodec().toMap(section)['body'];
  return body is Map && body['asset'] is String
      ? body['asset'] as String
      : null;
}

/// A file body as an attachment shows it (§7.13): its MIME type, and either
/// its bytes or the asset id they are stored under.
class WebworkFileBody {
  const WebworkFileBody({required this.mimeType, this.bytes, this.assetId});

  /// The section's `body_type`.
  final String mimeType;

  /// The exact bytes; null when the body names an asset ([assetId]).
  final Uint8List? bytes;

  /// The asset id of a `{asset}` body, whose bytes the document's asset
  /// store holds.
  final String? assetId;
}

/// The file body of a foreign section (§7.13), or null for a section that
/// is not one. A `text/*` body is its text's UTF-8 bytes, a base64 body its
/// decoded bytes, an `{asset}` body the asset id; a body this cannot read is
/// a [FormatException] naming the section.
WebworkFileBody? webworkFileBody(WebworkSection section) {
  if (!section.isOpaque) return null;
  final map = const WebworkSectionCodec().toMap(section);
  final type = section.typeName;
  final body = map['body'];
  if (body is Map && body['asset'] is String) {
    return WebworkFileBody(mimeType: type, assetId: body['asset'] as String);
  }
  if (body is! String) {
    throw FormatException(
      'Section "${section.headline}" holds no file body it can read',
    );
  }
  if (WebworkBodyTypes.isText(type)) {
    return WebworkFileBody(
      mimeType: type,
      bytes: Uint8List.fromList(utf8.encode(body)),
    );
  }
  try {
    return WebworkFileBody(
      mimeType: type,
      bytes: base64.decode(body.replaceAll(RegExp(r'\s'), '')),
    );
  } on FormatException {
    throw FormatException(
      'Section "${section.headline}" holds a body that is not base64',
    );
  }
}
