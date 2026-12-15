/// The kinds of file Webwork offers to `tom_storage_ui`'s dialogs and flows:
/// the three document forms (D1 §5, §6), each a [TomStorageFileKind].
library;

import 'package:tom_storage_ui/tom_storage_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../shell/dialogs.dart' show webworkFormatConsequence;

/// [format] as a kind of file: its extension, its label and what choosing
/// it means.
TomStorageFileKind webworkStorageKindOf(WebworkDocumentFormat format) =>
    switch (format) {
      WebworkDocumentFormat.folderBundle => _folder,
      WebworkDocumentFormat.zipBundle => _zip,
      WebworkDocumentFormat.kdbx => _kdbx,
    };

/// The format a kind of [webworkStorageKinds] stands for.
WebworkDocumentFormat webworkFormatOfStorageKind(TomStorageFileKind kind) =>
    WebworkDocumentFormat.values.byName(kind.id);

/// Every Webwork document form, in the order a dialog lists them.
final List<TomStorageFileKind> webworkStorageKinds = [
  for (final format in WebworkDocumentFormat.values)
    webworkStorageKindOf(format),
];

/// The kinds of [formats], in [webworkStorageKinds]' order.
List<TomStorageFileKind> webworkStorageKindsOf(
  Set<WebworkDocumentFormat> formats,
) => [
  for (final format in WebworkDocumentFormat.values)
    if (formats.contains(format)) webworkStorageKindOf(format),
];

/// The name [locator]'s document goes by: its last path segment, without
/// the Webwork extension — what W14 offers as the new document's name.
String webworkDocumentNameOf(String locator) =>
    tomStorageNameOf(locator, webworkStorageKinds);

final TomStorageFileKind _folder = TomStorageFileKind(
  id: WebworkDocumentFormat.folderBundle.name,
  extension: WebworkDocumentFormat.folderBundle.extension,
  label: 'Folder bundle (.webwork/) — plaintext',
  description: webworkFormatConsequence(WebworkDocumentFormat.folderBundle),
  isDirectory: true,
);

final TomStorageFileKind _zip = TomStorageFileKind(
  id: WebworkDocumentFormat.zipBundle.name,
  extension: WebworkDocumentFormat.zipBundle.extension,
  label: 'ZIP bundle (.webwork.zip) — plaintext',
  description: webworkFormatConsequence(WebworkDocumentFormat.zipBundle),
  contentType: 'application/zip',
);

final TomStorageFileKind _kdbx = TomStorageFileKind(
  id: WebworkDocumentFormat.kdbx.name,
  extension: WebworkDocumentFormat.kdbx.extension,
  label: 'Encrypted KDBX (.webwork.kdbx) — holds passwords',
  description: webworkFormatConsequence(WebworkDocumentFormat.kdbx),
  contentType: 'application/x-keepass2',
);
