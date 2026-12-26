/// The one place a session's notification entries are raised into and read
/// from (D4 §2.10), and the device-local history they go to when done or
/// dismissed.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';

import '../settings/notification_settings.dart';
import 'notification.dart';

/// What changed in a [WebworkNotificationCenter].
enum WebworkNotificationChangeKind {
  /// An entry raised, or raised again under its key.
  raised,

  /// An entry read, resolved, dismissed or cleared.
  updated,
}

/// One change of a [WebworkNotificationCenter], naming the entry as it is
/// now.
class WebworkNotificationChange {
  const WebworkNotificationChange(this.kind, this.entry);

  final WebworkNotificationChangeKind kind;
  final WebworkNotification entry;
}

/// Where the device-local history is kept between sessions: a file in the
/// app's device storage, IndexedDB in the browser. Not synced.
abstract interface class WebworkNotificationHistoryStore {
  Future<List<WebworkNotification>> load();
  Future<void> save(List<WebworkNotification> history);
}

/// The history in one JSON file on a [TomBundleMedium] — the device medium a
/// root keeps its other device state on.
class WebworkMediumNotificationHistory
    implements WebworkNotificationHistoryStore {
  WebworkMediumNotificationHistory(this.medium, {this.path = defaultPath});

  /// The file it is kept in.
  static const defaultPath = 'notifications.webwork.json';

  final TomBundleMedium medium;
  final String path;

  @override
  Future<List<WebworkNotification>> load() async {
    if (!await medium.exists(path)) return const [];
    try {
      final decoded = jsonDecode(utf8.decode(await medium.readBytes(path)));
      if (decoded is! List) return const [];
      return [for (final e in decoded) ?WebworkNotification.fromJson(e)];
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> save(List<WebworkNotification> history) => medium.writeBytes(
    path,
    Uint8List.fromList(
      utf8.encode(jsonEncode([for (final e in history) e.toJson()])),
    ),
  );
}

/// A session's notification entries (D4 §2.10): [raise], [resolve],
/// [dismiss], the open entries and the history, and [changes] — a
/// **synchronous** broadcast stream like the D2 §8.2 change stream, so a
/// listener sees an entry in the turn it was raised.
///
/// - **One entry per key.** A second raise with the same `dedupeKey`
///   replaces the first; an entry the user already read stays read unless
///   it became more severe.
/// - **Sources.** An entry whose source is off for the panel
///   ([WebworkNotificationSettings.showsInPanel]) is not raised.
/// - **Dismissed conditions stay dismissed.** A derived entry raised again
///   for a condition the user dismissed stays hidden until the condition is
///   resolved.
/// - **The list.** Open entries (unread, read) and done ones, until Clear
///   done; dismissed ones leave the list at once.
/// - **The history.** Done and dismissed entries, device-local and bounded
///   by the settings (30 days, 500 entries by default). An entry about an
///   encrypted document is kept in memory only.
class WebworkNotificationCenter {
  WebworkNotificationCenter({
    WebworkNotificationSettings Function()? settings,
    DateTime Function()? clock,
    this.historyStore,
  }) : _settings = settings ?? (() => WebworkNotificationSettings.defaults),
       _clock = clock ?? DateTime.now;

  final WebworkNotificationSettings Function() _settings;
  final DateTime Function() _clock;

  /// Where the history is kept; null: for the session only.
  WebworkNotificationHistoryStore? historyStore;

  final List<WebworkNotification> _list = [];
  final List<WebworkNotification> _history = [];
  final Set<String> _dismissed = {};
  final StreamController<WebworkNotificationChange> _changes =
      StreamController.broadcast(sync: true);
  bool _disposed = false;

  /// The list: open entries and done ones not yet cleared, newest first.
  List<WebworkNotification> get entries =>
      List<WebworkNotification>.unmodifiable(
        <WebworkNotification>[..._list]..sort(_newestFirst),
      );

  /// The done and dismissed entries, newest first, within the bound.
  List<WebworkNotification> get history =>
      List<WebworkNotification>.unmodifiable(
        <WebworkNotification>[..._history]..sort(_newestFirst),
      );

  /// Changes, synchronously.
  Stream<WebworkNotificationChange> get changes => _changes.stream;

  /// The unread entries on the list: the panel's badge.
  int get unreadCount =>
      _list.where((e) => e.state == WebworkNotificationState.unread).length;

  /// The open entry under [dedupeKey], or null.
  WebworkNotification? entryFor(String dedupeKey) =>
      _list.where((e) => e.dedupeKey == dedupeKey).firstOrNull;

  static int _newestFirst(WebworkNotification a, WebworkNotification b) =>
      b.raisedAt.compareTo(a.raisedAt);

  /// Reads the history back from [historyStore].
  Future<void> loadHistory() async {
    final store = historyStore;
    if (store == null) return;
    final loaded = await store.load();
    _history
      ..removeWhere((e) => !e.memoryOnly)
      ..addAll(loaded.where((e) => !e.memoryOnly));
    _bound();
  }

  /// Raises [entry]; answers it as kept, or null when its source is off for
  /// the panel or its condition was dismissed.
  WebworkNotification? raise(WebworkNotification entry) {
    if (_disposed) return null;
    if (!_settings().showsInPanel(entry.kind.source)) return null;
    final key = entry.dedupeKey;
    if (_dismissed.contains(key)) return null;
    final index = _list.indexWhere((e) => e.dedupeKey == key);
    var raised = entry.copyWith(state: WebworkNotificationState.unread);
    if (index >= 0) {
      final before = _list[index];
      final keepsRead =
          before.state == WebworkNotificationState.read &&
          entry.severity.index <= before.severity.index;
      if (keepsRead) {
        raised = raised.copyWith(state: WebworkNotificationState.read);
      }
      _list[index] = raised;
    } else {
      _list.add(raised);
    }
    _emit(WebworkNotificationChangeKind.raised, raised);
    return raised;
  }

  /// The condition behind [dedupeKey] is resolved (a conflict reviewed, the
  /// queue delivered, a reminder completed): its entry is done and goes to
  /// the history, and a dismissed condition may raise again.
  bool resolve(String dedupeKey) {
    _dismissed.remove(dedupeKey);
    final index = _list.indexWhere((e) => e.dedupeKey == dedupeKey && e.isOpen);
    if (index < 0) return false;
    final done = _list[index].copyWith(state: WebworkNotificationState.done);
    _list[index] = done;
    _toHistory(done);
    _emit(WebworkNotificationChangeKind.updated, done);
    return true;
  }

  /// The user dismissed [dedupeKey]: it leaves the list for the history. A
  /// derived entry stays hidden until its condition is resolved; dismissing
  /// does not touch the item it is about.
  bool dismiss(String dedupeKey) {
    final index = _list.indexWhere((e) => e.dedupeKey == dedupeKey);
    if (index < 0) return false;
    final entry = _list.removeAt(index);
    final dismissed = entry.copyWith(state: WebworkNotificationState.dismissed);
    if (entry.isOpen) {
      _dismissed.add(dedupeKey);
      _toHistory(dismissed);
    }
    _emit(WebworkNotificationChangeKind.updated, dismissed);
    return true;
  }

  /// The user read [dedupeKey].
  bool markRead(String dedupeKey) {
    final index = _list.indexWhere(
      (e) =>
          e.dedupeKey == dedupeKey &&
          e.state == WebworkNotificationState.unread,
    );
    if (index < 0) return false;
    final read = _list[index].copyWith(state: WebworkNotificationState.read);
    _list[index] = read;
    _emit(WebworkNotificationChangeKind.updated, read);
    return true;
  }

  /// **Mark all read.**
  void markAllRead() {
    for (final entry in _list.toList()) {
      if (entry.state == WebworkNotificationState.unread) {
        markRead(entry.dedupeKey);
      }
    }
  }

  /// **Clear done**: the done entries leave the list (they are in the
  /// history already).
  void clearDone() {
    for (final entry in _list.toList()) {
      if (entry.state == WebworkNotificationState.done) {
        _list.remove(entry);
        _emit(WebworkNotificationChangeKind.updated, entry);
      }
    }
  }

  void _toHistory(WebworkNotification entry) {
    _history
      ..removeWhere((e) => e.dedupeKey == entry.dedupeKey)
      ..add(entry);
    _bound();
    final store = historyStore;
    if (store != null) {
      unawaited(
        store.save([
          for (final e in history)
            if (!e.memoryOnly) e,
        ]),
      );
    }
  }

  /// The history within the settings' bound: the last [days] days and
  /// [entries] entries, whichever is reached first.
  void _bound() {
    final settings = _settings();
    final oldest = _clock().subtract(Duration(days: settings.historyDays));
    _history.removeWhere((e) => e.raisedAt.isBefore(oldest));
    if (_history.length > settings.historyEntries) {
      _history.sort(_newestFirst);
      _history.removeRange(settings.historyEntries, _history.length);
    }
  }

  void _emit(WebworkNotificationChangeKind kind, WebworkNotification entry) {
    if (!_changes.isClosed) {
      _changes.add(WebworkNotificationChange(kind, entry));
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_changes.close());
  }
}
