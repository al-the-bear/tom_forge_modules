/// The shell's sources of notification entries (D4 §2.10): what the app
/// state already knows — sync states, the annotation stores, script runs,
/// keys, the settings container, AI, the local copies, appointments — raised
/// into the session's `WebworkNotificationCenter` and resolved when the
/// condition goes. The reminder clock (`07_woneb6`) and the review rounds
/// raise their own kinds into the same center.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tom_calendar_model/tom_calendar_model.dart'
    show CalendarAlertLead, CalendarAppointment;
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_core_storage/tom_core_storage.dart' show TomRateLimitKind;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../scripting/script_result_presentation.dart'
    show WebworkScriptRunState;
import '../shell/app_state.dart';
import '../shell/panels/settings_storage_banner.dart'
    show WebworkSettingsStorageState;
import '../shell/status_line.dart' show webworkDocumentDisplayName;

/// How long a document may be offline with unsynced work before it is an
/// entry (D28 §8's "offline for long").
const webworkOfflineLongAfter = Duration(minutes: 30);

/// The name an entry gives a place: a document's display name, or a
/// folder's last segment (an annotation store serves a folder).
String webworkPlaceName(String locator) {
  try {
    return webworkDocumentDisplayName(locator);
  } on FormatException {
    final trimmed = locator.endsWith('/')
        ? locator.substring(0, locator.length - 1)
        : locator;
    final cut = trimmed.lastIndexOf(RegExp(r'[/\\:]'));
    return cut < 0 ? trimmed : trimmed.substring(cut + 1);
  }
}

/// The dedupe keys the sources raise under, by kind and subject: a second
/// raise replaces the first, and the condition's end resolves it.
abstract final class WebworkNotificationKeys {
  static String syncConflict(String locator) => 'sync.conflict:$locator';
  static String syncRefused(String locator) => 'sync.refused:$locator';
  static String keyNeeded(String locator) => 'setup.key:$locator';
  static String localCopy(String locator) => 'setup.localCopy:$locator';
  static const settings = 'setup.settings';
  static const ai = 'setup.ai';
  static String undelivered(String folder) => 'annotations.undelivered:$folder';
  static String team(String folder, String id) => 'team:$folder:$id';
  static String anchorLost(String folder, String id) =>
      'anchorLost:$folder:$id';
  static String script(String locator, String sectionId, String runId) =>
      'script:$locator#$sectionId:$runId';

  /// One occurrence of an appointment, the prefix of its alerts' keys.
  static String appointment(String locator, String id, DateTime start) =>
      'appointment:$locator:$id:${start.toUtc().toIso8601String()}';

  /// One alert of an occurrence: [lead] before its start.
  static String appointmentAlert(
    String locator,
    String id,
    DateTime start,
    CalendarAlertLead lead,
  ) => '${appointment(locator, id, start)}:${lead.encode()}';
}

/// What a setup entry asks for — its action (`data['setup']`).
abstract final class WebworkSetupKinds {
  static const key = 'key';
  static const settings = 'settings';
  static const ai = 'ai';
  static const localCopy = 'localCopy';
}

/// Raises the app state's conditions and events into its notification
/// center, and resolves them when they end. Built by `WebworkAppState`.
class WebworkNotificationSources {
  WebworkNotificationSources(
    this.app, {
    this.tick = const Duration(minutes: 1),
  });

  final WebworkAppState app;

  /// How often the appointments are looked at while an open document holds a
  /// calendar; with none, no timer runs.
  @visibleForTesting
  final Duration tick;

  WebworkNotificationCenter get _center => app.notifications;
  ForgeTextScope get _texts => ForgeTextScope(webworkUiScope());

  final Set<String> _raised = {};
  final Map<String, Set<String>> _seen = {};
  final Map<String, (String, int)> _scriptsSeen = {};
  Timer? _timer;
  bool _started = false;

  /// Starts following the app state.
  void start() {
    if (_started) return;
    _started = true;
    app.sync.addListener(_sync);
    app.annotations?.addListener(_annotations);
    app.scripts.addListener(_scripts);
    app.settingsStorage?.addListener(_settings);
    app.ai.addListener(_aiServerSetup);
    app.autosave?.failing.addListener(_localCopies);
    app.tabs.addListener(_keys);
    app.workspace.addListener(_appointments);
    refresh();
  }

  /// Reads every source again now.
  void refresh() {
    _sync();
    _annotations();
    _scripts();
    _settings();
    _aiServerSetup();
    _localCopies();
    _keys();
    _appointments();
  }

  void dispose() {
    _timer?.cancel();
    for (final timer in _snoozed.values) {
      timer.cancel();
    }
    _snoozed.clear();
    if (!_started) return;
    app.sync.removeListener(_sync);
    app.annotations?.removeListener(_annotations);
    app.scripts.removeListener(_scripts);
    app.settingsStorage?.removeListener(_settings);
    app.ai.removeListener(_aiServerSetup);
    app.autosave?.failing.removeListener(_localCopies);
    app.tabs.removeListener(_keys);
    app.workspace.removeListener(_appointments);
  }

  DateTime get _now => app.clock.now();

  String _name(String locator) => webworkPlaceName(locator);

  /// Raises [entry] once per condition: the same condition raised again
  /// (every change of the source) replaces nothing until it ended.
  void _hold(String key, WebworkNotification Function() entry) {
    if (_raised.contains(key)) return;
    if (_center.raise(entry()) != null) _raised.add(key);
  }

  void _end(String key) {
    if (_raised.remove(key)) _center.resolve(key);
  }

  /// Ends every held condition under [prefix] that [still] does not hold.
  void _endAllBut(String prefix, Set<String> still) {
    for (final key in _raised.toList()) {
      if (key.startsWith(prefix) && !still.contains(key)) _end(key);
    }
  }

  /// Snoozes [entry] by [step] (`5m`, `1h`, `tomorrow`, …): it is done now
  /// and raised again then (D4 §2.10).
  void snooze(WebworkNotification entry, String step) {
    final by = WebworkNotificationSettings.snoozeDelay(step, _now);
    if (by == null) return;
    _center.resolve(entry.dedupeKey);
    _snoozed[entry.dedupeKey]?.cancel();
    _snoozed[entry.dedupeKey] = Timer(by, () {
      _snoozed.remove(entry.dedupeKey);
      _center.raise(entry.copyWith(raisedAt: _now));
    });
  }

  final Map<String, Timer> _snoozed = {};

  // ── Sync (D28 §8) ───────────────────────────────────────────────────────

  void _sync() {
    final conflicts = <String>{};
    final refused = <String>{};
    final keys = <String>{};
    for (final entry in app.sync.statuses.entries) {
      final locator = entry.key;
      final status = entry.value;
      final anchor = [WebworkNotificationAnchor(documentLocator: locator)];
      if (status.state == TomSyncState.conflicted) {
        final key = WebworkNotificationKeys.syncConflict(locator);
        conflicts.add(key);
        _hold(
          key,
          () => WebworkNotification(
            kind: WebworkNotificationKind.syncConflict,
            severity: WebworkNotificationSeverity.important,
            summary: _texts.texts.count(
              'notifications.syncConflictMessage',
              status.conflicts.length,
              params: {
                'count': status.conflicts.length,
                'document': _name(locator),
              },
            ),
            raisedAt: _now,
            dedupeKey: key,
            anchors: anchor,
          ),
        );
      }
      final kind = status.rateLimitKind;
      final last = status.lastSyncedAt;
      final offlineLong =
          status.offline &&
          status.state != TomSyncState.clean &&
          last != null &&
          _now.difference(last) > webworkOfflineLongAfter;
      if (kind == TomRateLimitKind.blocked ||
          kind == TomRateLimitKind.quota ||
          offlineLong) {
        final key = WebworkNotificationKeys.syncRefused(locator);
        refused.add(key);
        _hold(
          key,
          () => WebworkNotification(
            kind: WebworkNotificationKind.syncRefused,
            severity: WebworkNotificationSeverity.important,
            summary: offlineLong
                ? _texts.text(
                    'notifications.syncOfflineMessage.text',
                    params: {'document': _name(locator)},
                  )
                : _texts.text(
                    'notifications.syncRefusedMessage.text',
                    params: {'document': _name(locator)},
                  ),
            raisedAt: _now,
            dedupeKey: key,
            anchors: anchor,
          ),
        );
      }
      if (status.keyRequiredReason != null) {
        keys.add(WebworkNotificationKeys.keyNeeded(locator));
      }
    }
    _endAllBut('sync.conflict:', conflicts);
    _endAllBut('sync.refused:', refused);
    _syncKeys = keys;
    _keys();
  }

  Set<String> _syncKeys = const {};

  // ── Keys (D4 §4.2): a document waiting for its key ─────────────────────

  void _keys() {
    final needed = <String, String>{
      for (final locator in app.tabs.lockedDocuments)
        WebworkNotificationKeys.keyNeeded(locator): locator,
      for (final key in _syncKeys) key: key.substring('setup.key:'.length),
    };
    for (final MapEntry(:key, value: locator) in needed.entries) {
      _hold(
        key,
        () => WebworkNotification(
          kind: WebworkNotificationKind.setupNeeded,
          severity: WebworkNotificationSeverity.important,
          summary: _texts.text(
            'notifications.keyNeededMessage.text',
            params: {'document': _name(locator)},
          ),
          raisedAt: _now,
          dedupeKey: key,
          origin: WebworkNotificationOrigin.derived,
          anchors: [WebworkNotificationAnchor(documentLocator: locator)],
          data: const {'setup': WebworkSetupKinds.key},
        ),
      );
    }
    _endAllBut('setup.key:', needed.keys.toSet());
  }

  // ── The settings container (D3 §1.4) ───────────────────────────────────

  void _settings() {
    final state = app.settingsStorage?.state;
    const key = WebworkNotificationKeys.settings;
    final locked = state == WebworkSettingsStorageState.locked;
    final unreadable = state == WebworkSettingsStorageState.unreadable;
    if (!locked && !unreadable) {
      _end(key);
      return;
    }
    _hold(
      key,
      () => WebworkNotification(
        kind: WebworkNotificationKind.setupNeeded,
        severity: WebworkNotificationSeverity.important,
        summary: locked
            ? _texts.text('notifications.settingsLockedMessage.text')
            : _texts.text('notifications.settingsUnreadableMessage.text'),
        raisedAt: _now,
        dedupeKey: key,
        origin: WebworkNotificationOrigin.derived,
        data: const {'setup': WebworkSetupKinds.settings},
      ),
    );
  }

  // ── AI not installed (D13 §8) ──────────────────────────────────────────

  void _aiServerSetup() {
    final ai = app.ai;
    const key = WebworkNotificationKeys.ai;
    final needsInstall =
        ai.serverInstall != null &&
        ai.switchFor(null).isOn &&
        !ai.isAvailable &&
        ai.unavailableReason != null;
    if (!needsInstall) {
      _end(key);
      return;
    }
    _hold(
      key,
      () => WebworkNotification(
        kind: WebworkNotificationKind.setupNeeded,
        summary: _texts.text('notifications.aiNotInstalledMessage.text'),
        raisedAt: _now,
        dedupeKey: key,
        origin: WebworkNotificationOrigin.derived,
        data: const {'setup': WebworkSetupKinds.ai},
      ),
    );
  }

  // ── Local copies that cannot be written (D4 §4.3) ──────────────────────

  void _localCopies() {
    final failing = app.autosave?.failing.value ?? const <String>{};
    final keys = <String>{};
    for (final locator in failing) {
      final key = WebworkNotificationKeys.localCopy(locator);
      keys.add(key);
      _hold(
        key,
        () => WebworkNotification(
          kind: WebworkNotificationKind.setupNeeded,
          // Unsaved work kept in memory only: urgent, the panel opens once.
          severity: WebworkNotificationSeverity.urgent,
          summary: _texts.text(
            'notifications.localCopyNotKeptMessage.text',
            params: {'document': _name(locator)},
          ),
          raisedAt: _now,
          dedupeKey: key,
          origin: WebworkNotificationOrigin.derived,
          anchors: [WebworkNotificationAnchor(documentLocator: locator)],
          data: const {'setup': WebworkSetupKinds.localCopy},
        ),
      );
    }
    _endAllBut('setup.localCopy:', keys);
  }

  // ── Annotations (D11 §7.3) ─────────────────────────────────────────────

  void _annotations() {
    final controller = app.annotations;
    if (controller == null) return;
    final undelivered = <String>{};
    for (final store in controller.stores) {
      final folder = store.scope.folder;
      final waiting = store.offlineFailures.length;
      if (waiting > 0) {
        final key = WebworkNotificationKeys.undelivered(folder);
        undelivered.add(key);
        _hold(
          key,
          () => WebworkNotification(
            kind: WebworkNotificationKind.annotationsUndelivered,
            severity: WebworkNotificationSeverity.important,
            summary: _texts.texts.count(
              'notifications.annotationsUndeliveredMessage',
              waiting,
              params: {'count': waiting, 'folder': _name(folder)},
            ),
            raisedAt: _now,
            dedupeKey: key,
            origin: WebworkNotificationOrigin.derived,
            anchors: [WebworkNotificationAnchor(documentLocator: folder)],
            data: {'folder': folder},
          ),
        );
      }
      _arrivals(store, controller.author);
    }
    _endAllBut('annotations.undelivered:', undelivered);
  }

  /// A colleague's new comments and todos, as a store's refresh brings
  /// them: a team entry each, or an anchor-lost entry when the block it is
  /// on is gone from its section. The first sight of a store records what
  /// it holds and raises nothing — that is not news.
  void _arrivals(TomAnnotationStore store, String me) {
    final folder = store.scope.folder;
    final first = !_seen.containsKey(folder);
    final seen = _seen.putIfAbsent(folder, () => <String>{});
    for (final MapEntry(key: anchor, value: bucket) in store.allAnchors()) {
      final arrivals = [
        for (final c in bucket.comments) (c.id, c.author, c.blockId),
        for (final t in bucket.todos) (t.item.id, t.item.author, t.blockId),
      ];
      for (final (id, author, blockId) in arrivals) {
        if (!seen.add('$anchor/$id') || first) continue;
        if (author == null || author == me) continue;
        _arrived(folder, anchor, id, author, blockId);
      }
    }
  }

  void _arrived(
    String folder,
    String anchor,
    String id,
    String author,
    String? blockId,
  ) {
    final holder = _holderOf(anchor);
    final section = holder == null
        ? null
        : app.workspace.documents[holder]!.sections[anchor];
    final lost =
        section != null &&
        blockId != null &&
        !webworkSectionHasBlock(section, blockId);
    // A section is named by its headline only — a password section too
    // (S9): never by its content.
    final headline = section?.headline ?? '';
    final name = headline.isEmpty ? anchor : headline;
    final anchors = [
      WebworkNotificationAnchor(
        documentLocator: holder ?? folder,
        itemId: anchor,
      ),
    ];
    if (lost) {
      _center.raise(
        WebworkNotification(
          kind: WebworkNotificationKind.annotationAnchorLost,
          summary: _texts.text(
            'notifications.anchorLostMessage.text',
            params: {'author': author, 'section': name},
          ),
          raisedAt: _now,
          dedupeKey: WebworkNotificationKeys.anchorLost(folder, id),
          anchors: anchors,
        ),
      );
      return;
    }
    _center.raise(
      WebworkNotification(
        kind: WebworkNotificationKind.teamAnnotation,
        summary: _texts.text(
          'notifications.teamAnnotationMessage.text',
          params: {'author': author, 'section': name},
        ),
        raisedAt: _now,
        dedupeKey: WebworkNotificationKeys.team(folder, id),
        anchors: anchors,
      ),
    );
  }

  /// The open document holding section [sectionId], or null.
  String? _holderOf(String sectionId) {
    for (final entry in app.workspace.documents.entries) {
      if (entry.value.sections.containsKey(sectionId)) return entry.key;
    }
    return null;
  }

  // ── Script runs (D33 §5.4) ─────────────────────────────────────────────

  void _scripts() {
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries) {
      for (final section in document.sections.values) {
        if (app.scripts.stateFor(locator, section.id) !=
            WebworkScriptRunState.finished) {
          continue;
        }
        final result = app.scripts.resultFor(locator, section.id);
        if (result == null) continue;
        final runId = result.record.runId;
        final at = '$locator#${section.id}';
        if (_scriptsSeen[at]?.$1 == runId) continue;
        _scriptsSeen[at] = (runId, 0);
        if (result.error == null) continue;
        final key = WebworkNotificationKeys.script(locator, section.id, runId);
        _center.raise(
          WebworkNotification(
            kind: WebworkNotificationKind.scriptRunFailed,
            severity: WebworkNotificationSeverity.important,
            summary: _texts.text(
              'notifications.scriptFailedMessage.text',
              params: {'section': section.headline},
            ),
            raisedAt: _now,
            dedupeKey: key,
            anchors: [
              WebworkNotificationAnchor(
                documentLocator: locator,
                itemId: section.id,
              ),
            ],
          ),
        );
      }
    }
  }

  // ── Appointments (D9, D11 sidecar) ─────────────────────────────────────

  /// Every timed appointment of an open document whose alert has come: its
  /// own alerts (D9 §2), else the `notifications` group's
  /// `appointmentAlerts`. Each alert of an occurrence is its own entry, raised
  /// once when its time comes; a later alert of the same occurrence replaces
  /// the one before it.
  void _appointments() {
    _armTimer();
    final now = _now.toUtc();
    final defaults = app.notificationSettings.value.appointmentAlertLeads;
    for (final locator in app.workspace.documents.keys) {
      final index = app.eventIndexFor(locator);
      if (index == null) continue;
      for (final entry in index.entries) {
        final series = entry.payload;
        if (series.allDay) continue;
        final leads = series.alerts ?? defaults;
        if (leads.isEmpty) continue;
        // Leads are kept soonest first: the last reaches furthest ahead.
        for (final start in series.occurrencesIn(
          now,
          now.add(leads.last.duration),
        )) {
          _appointmentAlert(locator, entry.ownerId, series, start, leads, now);
        }
      }
    }
  }

  /// Raises the alert of [series]'s occurrence at [start] whose time has come
  /// — the shortest such lead — and ends the earlier ones it replaces.
  void _appointmentAlert(
    String locator,
    String ownerId,
    CalendarAppointment series,
    DateTime start,
    List<CalendarAlertLead> leads,
    DateTime now,
  ) {
    final due = leads.where(
      (lead) => !now.isBefore(start.subtract(lead.duration)),
    );
    if (due.isEmpty) return;
    final lead = due.first;
    final key = WebworkNotificationKeys.appointmentAlert(
      locator,
      series.id,
      start,
      lead,
    );
    _endAllBut(
      '${WebworkNotificationKeys.appointment(locator, series.id, start)}:',
      {key},
    );
    final until = start.difference(now);
    final (unit, amount) = until.inMinutes < 1
        ? ('now', 0)
        : until.inMinutes < 120
        ? ('minutes', until.inMinutes)
        : until.inHours < 48
        ? ('hours', until.inHours)
        : ('days', until.inDays);
    _hold(
      key,
      () => WebworkNotification(
        kind: WebworkNotificationKind.appointmentStarting,
        severity: WebworkNotificationSeverity.important,
        summary: _texts.text(
          'notifications.appointmentStartingMessage.text',
          params: {'title': series.title, 'unit': unit, 'amount': amount},
        ),
        raisedAt: _now,
        dedupeKey: key,
        anchors: [
          WebworkNotificationAnchor(documentLocator: locator, itemId: ownerId),
        ],
        data: {'appointment': series.id, 'alert': lead.encode()},
      ),
    );
  }

  /// Runs the minute timer while an open document holds a calendar section,
  /// and stops it when none does.
  void _armTimer() {
    final calendars = app.workspace.documents.values.any(
      (document) => document.sections.values.any(
        (section) => section.type == WebworkBodyKind.calendar,
      ),
    );
    if (!calendars) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(tick, (_) => _appointments());
    }
  }
}
