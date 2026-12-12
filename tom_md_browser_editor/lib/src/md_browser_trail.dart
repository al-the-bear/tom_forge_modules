// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';

// ============================================================
// DEBUG MODE SWITCH — MD Browser component (tom_md_browser_editor)
// ============================================================
// true  → event trail + heartbeat + FlutterError intercept enabled
// false → no trail, no heartbeat, no intercept
//
// KEEP THIS FLAG. Do NOT remove even when not actively debugging.
// Flip to true whenever investigating freezes, unexpected rebuilds, lost
// navigation or a reveal that lands in the wrong place.
//
// Not const: a host (an app's `--trail=mdbrowser`) or a test switches it at
// run time, before the view is built.
// ============================================================
// ignore: prefer_const_declarations
bool kMdBrowserDebug = false;

/// Logs a timestamped event of the MD Browser component (nothing while
/// [kMdBrowserDebug] is off).
///
/// Filter the output with the component prefix:
///   flutter run 2>&1 | grep '\[MB'
void mdBrowserTrail(String event) {
  if (!kMdBrowserDebug) return;
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final ts =
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
      '.${now.millisecond.toString().padLeft(3, '0')}';
  debugPrint('[MB $ts] $event');
}

/// Reports [error] from [where] to the trail and to Flutter (also when the
/// trail is off: the flag silences the trail, never error reporting).
void mdBrowserReport(Object error, StackTrace stack, String where) {
  mdBrowserTrail('error in $where: $error');
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'tom_md_browser_editor',
      context: ErrorDescription('while $where'),
    ),
  );
}
