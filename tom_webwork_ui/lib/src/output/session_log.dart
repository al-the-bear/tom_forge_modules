/// The session's diagnostics, kept for the Output view (D4 §2.11, D3 §7.1):
/// every event goes to the root's own sink — a rolling file on the desktop —
/// and into `tom_basics`' bounded in-memory ring, whose events the Output
/// view's Webwork, Sync and AI transport channels show.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_basics/diagnostics.dart';

/// [TomDiagnostics] that forwards to [sink] and keeps the recent events in
/// [ring], telling its listeners of each.
class WebworkSessionLog extends ChangeNotifier implements TomDiagnostics {
  WebworkSessionLog({
    this.sink = const TomNullDiagnostics(),
    TomInMemoryDiagnostics? ring,
  }) : ring = ring ?? TomInMemoryDiagnostics(capacity: _defaultCapacity);

  /// Events kept in memory: above the largest default channel bound, so a
  /// channel's own bound is what trims it.
  static const _defaultCapacity = 10000;

  /// Where every event also goes: the root's file sink, or nothing.
  final TomDiagnostics sink;

  /// The recent events, oldest first.
  final TomInMemoryDiagnostics ring;

  bool _due = false;
  bool _disposed = false;

  @override
  void log(TomDiagnosticEvent event) {
    sink.log(event);
    ring.log(event);
    // Once per burst, and never inside the build that logged: a view that
    // rebuilds on it would otherwise be marked dirty while it builds.
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
