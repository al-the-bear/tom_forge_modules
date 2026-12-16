/// The drop target a composition root sets as the shell's file-drop seam
/// (`WebworkAppState.fileDrop`, D2 §2.5).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'test_host_io.dart' if (dart.library.js_interop) 'test_host_web.dart';

/// Whether [webworkFileDrop] builds its drop region; null decides by the
/// process. Under `flutter test` no platform plugin is registered, and the
/// region's plugin call fails in every test that builds a tab, so there it
/// gives the child back unwrapped; a test of the region itself sets this.
@visibleForTesting
bool? debugWebworkFileDropEnabled;

/// Wraps [child] in a drop target for files dragged in from the operating
/// system, and calls [onFiles] with every file that could be read: its name
/// (the reader's, else the suggested one) and its exact bytes. A drop that
/// carries no file — a text selection, a link — is not taken.
Widget webworkFileDrop(
  BuildContext context, {
  required void Function(List<WebworkDroppedFile> files) onFiles,
  required Widget child,
}) {
  if (!(debugWebworkFileDropEnabled ?? !webworkRunsUnderFlutterTest)) {
    return child;
  }
  return _region(onFiles: onFiles, child: child);
}

Widget _region({
  required void Function(List<WebworkDroppedFile> files) onFiles,
  required Widget child,
}) => DropRegion(
  formats: Formats.standardFormats,
  hitTestBehavior: HitTestBehavior.translucent,
  onDropOver: (event) =>
      event.session.allowedOperations.contains(DropOperation.copy)
      ? DropOperation.copy
      : DropOperation.none,
  onPerformDrop: (event) async {
    final files = <WebworkDroppedFile>[];
    for (final item in event.session.items) {
      final file = await _read(item);
      if (file != null) files.add(file);
    }
    if (files.isNotEmpty) onFiles(files);
  },
  child: child,
);

/// The file [item] carries, or null when it carries none or reading failed.
Future<WebworkDroppedFile?> _read(DropItem item) async {
  final reader = item.dataReader;
  if (reader == null) return null;
  final suggested = await reader.getSuggestedName();
  final done = Completer<WebworkDroppedFile?>();
  final progress = reader.getFile(
    null,
    (file) async {
      try {
        final bytes = await file.readAll();
        done.complete(
          WebworkDroppedFile(
            name: file.fileName ?? suggested ?? '',
            bytes: bytes,
          ),
        );
      } catch (_) {
        // A file the reader announced and could not deliver is left out; the
        // others of the drop still become items.
        done.complete(null);
      }
    },
    onError: (_) {
      if (!done.isCompleted) done.complete(null);
    },
  );
  if (progress == null) return null;
  return done.future;
}
