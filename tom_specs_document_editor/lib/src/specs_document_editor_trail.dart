// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';

// ============================================================
// DEBUG MODE SWITCH — TomSpecs document editor (tom_specs_document_editor)
// ============================================================
// true  → event trail + heartbeat + FlutterError intercept enabled
// false → no trail, no heartbeat, no intercept
//
// KEEP THIS FLAG. Do NOT remove even when not actively debugging.
// Flip to true whenever investigating freezes, unexpected rebuilds, lost
// edits, an undo that restores the wrong state or a root switch that shows
// the wrong projection.
//
// Not const: a host (an app's `--trail=specs`) or a test switches it at run
// time, before the editor is built.
// ============================================================
// ignore: prefer_const_declarations
bool kSpecsDocumentEditorDebug = false;

/// Logs a timestamped event of the document editor (nothing while
/// [kSpecsDocumentEditorDebug] is off).
///
/// Filter the output with the component prefix:
///   flutter run 2>&1 | grep '\[SD'
void specsDocumentEditorTrail(String event) {
  if (!kSpecsDocumentEditorDebug) return;
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final ts =
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
      '.${now.millisecond.toString().padLeft(3, '0')}';
  debugPrint('[SD $ts] $event');
}

/// Reports [error] from [where] to the trail and to Flutter (also when the
/// trail is off: the flag silences the trail, never error reporting).
void specsDocumentEditorReport(Object error, StackTrace stack, String where) {
  specsDocumentEditorTrail('error in $where: $error');
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'tom_specs_document_editor',
      context: ErrorDescription('while $where'),
    ),
  );
}
