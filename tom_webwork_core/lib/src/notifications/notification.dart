/// The right panel's notification entry (D4 §2.10): one in-app entry for
/// every source, shaped like D18's `NotificationEvent` (D18 §4.1), so wave
/// 3's events land here without a second model. Plain Dart: the sync engine,
/// the agent tools, the reminder clock and later the D18 router raise entries
/// with no widget tree.
library;

import 'package:meta/meta.dart';

/// What an entry is about — a closed set (D4 §2.10's table). A new kind is a
/// code change with its tile, never a free string: every consumer dispatches
/// it through a `switch` expression without a default, so a new kind is a
/// compile error until every consumer handles it (D18 §4.2).
enum WebworkNotificationKind {
  /// An item's due or reminder time (part-todo-views).
  reminderDue,

  /// A D9 calendar appointment or a D11 sidecar appointment at its alert.
  appointmentStarting,

  /// A colleague's new comment, reply or todo on a loaded document.
  teamAnnotation,

  /// A member's returned review copy (part-review).
  reviewCopyReturned,

  /// A message of a conversation (part-messaging; wave 1b2).
  messageReceived,

  /// A prompt's result kept (wave 1b2).
  aiItemsChanged,

  /// A prompt whose result is previewed and not yet kept (wave 1b2).
  aiDecisionPending,

  /// A prompt's error (wave 1b2).
  aiPromptFailed,

  /// A script run that finished with errors (D33 §5.4).
  scriptRunFailed,

  /// A document whose sync is `conflicted` (D28 §8).
  syncConflict,

  /// A key or token needed, the settings container locked or unreadable, AI
  /// not installed, a device-local copy that cannot be written.
  setupNeeded,

  /// A sync blocked, refused, or offline for long (D28 §8).
  syncRefused,

  /// The D11 §7.3 queue failing to deliver annotations.
  annotationsUndelivered,

  /// An annotation that arrived on an anchor that no longer resolves (D11
  /// §7.3).
  annotationAnchorLost,

  /// D18 §4.2: the planner replanned (D20; wave 3).
  replanOccurred,

  /// D18 §4.2: a calendar event conflicts (D16; wave 3).
  eventConflictDetected,

  /// D18 §4.2: a milestone moved (D19; wave 3).
  milestoneShifted,

  /// D18 §4.2: a mail the triage flagged (D17; wave 3).
  mailTriageAlert;

  /// The source the panel's filter chips and the `notifications` settings
  /// group sort it under.
  WebworkNotificationSource get source => switch (this) {
    reminderDue => WebworkNotificationSource.reminders,
    appointmentStarting => WebworkNotificationSource.calendar,
    eventConflictDetected => WebworkNotificationSource.calendar,
    teamAnnotation => WebworkNotificationSource.team,
    reviewCopyReturned => WebworkNotificationSource.team,
    annotationAnchorLost => WebworkNotificationSource.team,
    messageReceived => WebworkNotificationSource.messages,
    mailTriageAlert => WebworkNotificationSource.messages,
    aiItemsChanged => WebworkNotificationSource.ai,
    aiDecisionPending => WebworkNotificationSource.ai,
    aiPromptFailed => WebworkNotificationSource.ai,
    syncConflict => WebworkNotificationSource.sync,
    syncRefused => WebworkNotificationSource.sync,
    annotationsUndelivered => WebworkNotificationSource.sync,
    scriptRunFailed => WebworkNotificationSource.app,
    setupNeeded => WebworkNotificationSource.app,
    replanOccurred => WebworkNotificationSource.reminders,
    milestoneShifted => WebworkNotificationSource.reminders,
  };

  /// Whether an entry of this kind waits for the user's decision, and so is
  /// in **Needs you** whatever its severity (D4 §2.10).
  bool get waitsForDecision => switch (this) {
    aiDecisionPending => true,
    reminderDue ||
    appointmentStarting ||
    teamAnnotation ||
    reviewCopyReturned ||
    messageReceived ||
    aiItemsChanged ||
    aiPromptFailed ||
    scriptRunFailed ||
    syncConflict ||
    setupNeeded ||
    syncRefused ||
    annotationsUndelivered ||
    annotationAnchorLost ||
    replanOccurred ||
    eventConflictDetected ||
    milestoneShifted ||
    mailTriageAlert => false,
  };
}

/// The sources of D4 §2.10's filter chips and of the `notifications` group's
/// per-source switches (D3 §1.2).
enum WebworkNotificationSource {
  reminders,
  calendar,
  team,
  ai,
  sync,
  messages,
  app,
}

/// D18's three severities.
enum WebworkNotificationSeverity { info, important, urgent }

/// Where an entry stands.
enum WebworkNotificationState {
  unread,
  read,

  /// Acted on or resolved.
  done,

  /// Hidden by the user.
  dismissed,
}

/// Whether an entry follows an item's state or records an event.
enum WebworkNotificationOrigin {
  /// Computed from an item's state (a reminder due): it follows the item.
  derived,

  /// An event that happened: dismissed by the user or resolved by its action.
  logged,
}

/// An item an entry is about: its id (D2) in the document at
/// [documentLocator]. A folder-scoped subject (an annotation store) names
/// the folder as its locator and no item.
@immutable
class WebworkNotificationAnchor {
  const WebworkNotificationAnchor({required this.documentLocator, this.itemId});

  final String documentLocator;

  /// The item (section) id, or null for the document or folder itself.
  final String? itemId;

  /// Whether the anchor names a document whose content is encrypted: an
  /// entry about it is kept in memory only (D4 §2.10, as D13 §12.7 keeps
  /// such trails).
  bool get isEncrypted =>
      documentLocator.toLowerCase().endsWith('.webwork.kdbx');

  Map<String, Object?> toJson() => {
    'document': documentLocator,
    'item': ?itemId,
  };

  static WebworkNotificationAnchor? fromJson(Object? json) {
    if (json is! Map) return null;
    final document = json['document'];
    final item = json['item'];
    if (document is! String) return null;
    return WebworkNotificationAnchor(
      documentLocator: document,
      itemId: item is String ? item : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WebworkNotificationAnchor &&
      other.documentLocator == documentLocator &&
      other.itemId == itemId;

  @override
  int get hashCode => Object.hash(documentLocator, itemId);
}

/// One entry of the right panel (D4 §2.10).
@immutable
class WebworkNotification {
  const WebworkNotification({
    required this.kind,
    required this.summary,
    required this.raisedAt,
    required this.dedupeKey,
    this.severity = WebworkNotificationSeverity.info,
    this.anchors = const [],
    this.state = WebworkNotificationState.unread,
    this.origin = WebworkNotificationOrigin.logged,
    this.data = const {},
  });

  final WebworkNotificationKind kind;
  final WebworkNotificationSeverity severity;

  /// Plain text, rendered when raised; never document content beyond the
  /// headlines it names, never a password section's content (S9).
  final String summary;

  /// The items it is about.
  final List<WebworkNotificationAnchor> anchors;

  final DateTime raisedAt;

  /// A stable key per logical event: a second raise with the same key
  /// replaces the first.
  final String dedupeKey;

  final WebworkNotificationState state;
  final WebworkNotificationOrigin origin;

  /// What the tile's actions need beyond the anchors (the folder a retry
  /// works on, which kind of setup is needed), as plain strings.
  final Map<String, String> data;

  /// Kept in memory only, never in the device-local history: it is about an
  /// encrypted document.
  bool get memoryOnly => anchors.any((a) => a.isEncrypted);

  /// Whether it is in **Needs you**: unread and important or urgent, or
  /// waiting for a decision.
  bool get needsYou =>
      (state == WebworkNotificationState.unread &&
          severity != WebworkNotificationSeverity.info) ||
      (kind.waitsForDecision &&
          (state == WebworkNotificationState.unread ||
              state == WebworkNotificationState.read));

  /// Whether it is still on the list (not yet done or dismissed).
  bool get isOpen =>
      state == WebworkNotificationState.unread ||
      state == WebworkNotificationState.read;

  WebworkNotification copyWith({
    WebworkNotificationState? state,
    WebworkNotificationSeverity? severity,
    String? summary,
    DateTime? raisedAt,
  }) => WebworkNotification(
    kind: kind,
    summary: summary ?? this.summary,
    raisedAt: raisedAt ?? this.raisedAt,
    dedupeKey: dedupeKey,
    severity: severity ?? this.severity,
    anchors: anchors,
    state: state ?? this.state,
    origin: origin,
    data: data,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'severity': severity.name,
    'summary': summary,
    'anchors': [for (final a in anchors) a.toJson()],
    'raisedAt': raisedAt.toUtc().toIso8601String(),
    'dedupeKey': dedupeKey,
    'state': state.name,
    'origin': origin.name,
    if (data.isNotEmpty) 'data': data,
  };

  /// An entry read back from [toJson]'s form, or null when it is not one (a
  /// kind this build does not know is skipped, not misread).
  static WebworkNotification? fromJson(Object? json) {
    if (json is! Map) return null;
    T? named<T extends Enum>(List<T> values, Object? name) =>
        values.where((v) => v.name == name).firstOrNull;
    final kind = named(WebworkNotificationKind.values, json['kind']);
    final summary = json['summary'];
    final raisedAt = DateTime.tryParse('${json['raisedAt']}');
    final key = json['dedupeKey'];
    if (kind == null || summary is! String || raisedAt == null) return null;
    if (key is! String) return null;
    final anchors = json['anchors'];
    final data = json['data'];
    return WebworkNotification(
      kind: kind,
      summary: summary,
      raisedAt: raisedAt,
      dedupeKey: key,
      severity:
          named(WebworkNotificationSeverity.values, json['severity']) ??
          WebworkNotificationSeverity.info,
      anchors: [
        if (anchors is List)
          for (final a in anchors) ?WebworkNotificationAnchor.fromJson(a),
      ],
      state:
          named(WebworkNotificationState.values, json['state']) ??
          WebworkNotificationState.done,
      origin:
          named(WebworkNotificationOrigin.values, json['origin']) ??
          WebworkNotificationOrigin.logged,
      data: {
        if (data is Map)
          for (final e in data.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
    );
  }

  @override
  String toString() =>
      'WebworkNotification(${kind.name} $dedupeKey ${state.name})';
}
