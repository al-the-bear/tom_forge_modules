/// The autosave (D4 §4.3, D3 §1.1 as amended): it writes the device-local
/// copy of every document with unsaved changes, and nothing else — Webwork
/// never saves to a document's storage by itself.
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, visibleForTesting;
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// Keeps the local copies ([WebworkLocalCopies]) of the documents with
/// unsaved changes current.
///
/// A change to a document schedules a write [_firstDelay] later (about two
/// seconds: the first keystrokes after a pause are kept quickly); while
/// editing goes on, the next write follows [interval] after the last one
/// (the device key `autosaveInterval`). A document that is clean when its
/// write comes is not written. [flush] writes every pending copy at once —
/// before the app quits, and on a phone when it goes to the background.
///
/// It never drops a copy on its own: a successful save does that
/// (`WebworkLifecycleController.save`), and so do Discard and Start fresh
/// ([discard]).
class WebworkAutosave {
  WebworkAutosave({
    required this.copies,
    required this.handleOf,
    required this.interval,
    this.diagnostics = const TomNullDiagnostics(),
  });

  /// Where the copies go.
  final WebworkLocalCopies copies;

  /// The open document at a locator, or null once it closed.
  final WebworkOpenDocument? Function(String locator) handleOf;

  /// The time between writes while editing goes on, read at every write.
  final Duration Function() interval;

  /// The time from the first change after a pause to its write.
  static const _firstDelay = Duration(seconds: 2);

  /// Where a failed write is reported. A write that fails is not retried by
  /// a timer of its own: the next change schedules the next attempt.
  final TomDiagnostics diagnostics;

  /// The documents whose last write failed (disk full, storage refused):
  /// their unsaved changes are, for now, kept only in memory — "unsaved —
  /// not kept on this device" (D4 §4.3). A later write that succeeds, a save
  /// or a discard takes a document off.
  ValueListenable<Set<String>> get failing => _failing;
  final ValueNotifier<Set<String>> _failing = ValueNotifier(const {});

  void _setFailing(String locator, bool failed) {
    final current = _failing.value;
    if (current.contains(locator) == failed) return;
    _failing.value = Set.unmodifiable(
      failed ? {...current, locator} : ({...current}..remove(locator)),
    );
  }

  final Map<String, Timer> _timers = {};
  final Map<String, DateTime> _lastWrites = {};
  final Map<String, Future<void>> _writing = {};
  bool _disposed = false;

  /// Whether a write of [locator]'s copy is waiting.
  @visibleForTesting
  bool isPending(String locator) => _timers.containsKey(locator);

  /// [locator]'s document changed: its copy is written [_firstDelay] after a
  /// pause in editing, else [interval] after the last write.
  void changed(String locator) {
    if (_disposed || _timers.containsKey(locator)) return;
    final last = _lastWrites[locator];
    final now = DateTime.now();
    var delay = _firstDelay;
    if (last != null) {
      final due = last.add(interval()).difference(now);
      if (due > delay) delay = due;
    }
    _timers[locator] = Timer(delay, () {
      _timers.remove(locator);
      unawaited(_write(locator));
    });
  }

  /// Writes every pending copy now, and waits for writes already running.
  Future<void> flush() async {
    final pending = _timers.keys.toList();
    for (final locator in pending) {
      _timers.remove(locator)?.cancel();
    }
    await Future.wait([
      for (final locator in pending) _write(locator),
      ..._writing.values,
    ]);
  }

  /// Writes [locator]'s copy now when its document has unsaved changes.
  Future<void> writeNow(String locator) {
    _timers.remove(locator)?.cancel();
    return _write(locator);
  }

  /// [locator] closed: nothing more is written for it. Its copy stays — the
  /// unsaved work comes back the next time it is opened.
  void forget(String locator) {
    _timers.remove(locator)?.cancel();
    _lastWrites.remove(locator);
    _setFailing(locator, false);
  }

  /// [locator] was saved: what its copy held is in storage now.
  void saved(String locator) => _setFailing(locator, false);

  /// The user discarded [locator]'s unsaved changes (Discard, Start fresh):
  /// its copy goes.
  Future<void> discard(String locator) async {
    forget(locator);
    await _writing[locator];
    await copies.drop(locator);
  }

  Future<void> _write(String locator) {
    final running = _writing[locator];
    // One write per document at a time; a change during it schedules the
    // next.
    if (running != null) return running;
    final open = handleOf(locator);
    if (open == null || !open.document.dirty) return Future.value();
    final write = () async {
      try {
        await copies.write(open);
        _lastWrites[locator] = DateTime.now();
        _setFailing(locator, false);
      } catch (error) {
        _setFailing(locator, true);
        // Logged with the error's type only (D3 §7.1): its text may carry
        // what it was built from.
        diagnostics.log(
          TomDiagnosticEvent(
            operation: 'webwork.autosave.failed',
            level: TomDiagnosticLevel.warn,
            fields: {'locator': locator, 'error': error.runtimeType.toString()},
          ),
        );
      } finally {
        _writing.remove(locator)?.ignore();
      }
    }();
    _writing[locator] = write;
    return write;
  }

  /// Stops every timer; nothing is written after it.
  void dispose() {
    _disposed = true;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _failing.dispose();
  }
}
