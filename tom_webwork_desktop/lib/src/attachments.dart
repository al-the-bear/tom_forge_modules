/// *Open externally* on the desktop (D2 §2.5): the attachment through a
/// scratch copy, handed to the platform's handler for its type. Both desktop
/// roots open an attachment this way; where each saves one is its own picker.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// Writes [file] to a fresh scratch folder of the system's temporary
/// directory and opens it with the platform's handler (`open` on macOS,
/// `xdg-open` on Linux, `start` on Windows); throws when the handler could not
/// be started or refused.
///
/// A scratch copy rather than a path into the document: a body lives inside
/// a bundle, a ZIP or a KDBX, never as a file of its own, and a handler that
/// edited the copy must not reach the document — the attachment view never
/// edits a body (format spec §3.6).
Future<void> webworkDesktopOpenExternally(WebworkAttachmentFile file) async {
  final folder = await Directory.systemTemp.createTemp('webwork-attachment-');
  final name = file.name.isEmpty ? 'attachment' : p.basename(file.name);
  final path = p.join(folder.path, name);
  await File(path).writeAsBytes(file.bytes, flush: true);
  final (command, arguments) = switch (Platform.operatingSystem) {
    'macos' => ('open', [path]),
    'windows' => ('cmd', ['/c', 'start', '', path]),
    _ => ('xdg-open', [path]),
  };
  final result = await Process.run(command, arguments);
  if (result.exitCode != 0) {
    throw ProcessException(
      command,
      arguments,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
}

/// Opens [uri] (a link of a document an office or PDF editor shows, or a
/// LibreOffice the system holds in quarantine) with the platform's handler:
/// what the office and PDF adapters call `openExternal` (07_woneb11).
Future<void> webworkDesktopOpenUri(Uri uri) async {
  final target = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  final (command, arguments) = switch (Platform.operatingSystem) {
    'macos' => ('open', [target]),
    'windows' => ('cmd', ['/c', 'start', '', target]),
    _ => ('xdg-open', [target]),
  };
  final result = await Process.run(command, arguments);
  if (result.exitCode != 0) {
    throw ProcessException(
      command,
      arguments,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
}
