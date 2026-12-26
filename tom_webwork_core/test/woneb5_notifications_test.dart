/// 06_woneb5: the notification entry model, its center and the
/// `notifications` settings group (D4 §2.10, D3 §1.2).
///
/// What these pin:
///
/// - N1: every kind has a source; the wave-3 kinds and `annotationAnchorLost`
///   exist; only the decision kind waits for a decision;
/// - N2: one entry per dedupe key — a raise replaces, a read entry stays read
///   unless it became more severe; changes arrive synchronously;
/// - N3: resolve marks done and records history; dismiss hides and keeps a
///   derived condition hidden until it is resolved; Clear done; Mark all read;
///   the unread count;
/// - N4: Needs you;
/// - N5: a source off for the panel raises nothing;
/// - N6: the history is bounded by days and entries, and kept on a medium
///   without the entries about encrypted documents;
/// - N7: the settings group round-trips, writes only what differs, and
///   refuses what it cannot read.
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

final t0 = DateTime.utc(2026, 12, 26, 10);

WebworkNotification entry(
  String key, {
  WebworkNotificationKind kind = WebworkNotificationKind.syncConflict,
  WebworkNotificationSeverity severity = WebworkNotificationSeverity.info,
  DateTime? at,
  String locator = 'mem:/w/a.webwork',
  WebworkNotificationOrigin origin = WebworkNotificationOrigin.logged,
}) => WebworkNotification(
  kind: kind,
  summary: 'about $key',
  raisedAt: at ?? t0,
  dedupeKey: key,
  severity: severity,
  origin: origin,
  anchors: [WebworkNotificationAnchor(documentLocator: locator, itemId: 's1')],
);

void main() {
  test('N1: every kind has a source; the wave-3 kinds exist', () {
    for (final kind in WebworkNotificationKind.values) {
      expect(kind.source, isA<WebworkNotificationSource>());
    }
    expect(
      WebworkNotificationKind.values.map((k) => k.name),
      containsAll([
        'annotationAnchorLost',
        'annotationsUndelivered',
        'replanOccurred',
        'eventConflictDetected',
        'milestoneShifted',
        'mailTriageAlert',
      ]),
    );
    expect(WebworkNotificationKind.values.where((k) => k.waitsForDecision), [
      WebworkNotificationKind.aiDecisionPending,
    ]);
  });

  test('N2: one entry per key; a read entry stays read unless more severe; '
      'changes arrive in the same turn', () {
    final center = WebworkNotificationCenter(clock: () => t0);
    final seen = <WebworkNotificationChange>[];
    center.changes.listen(seen.add);
    center.raise(entry('k'));
    expect(seen, hasLength(1), reason: 'synchronous');
    center.markRead('k');
    center.raise(entry('k'));
    expect(center.entries.single.state, WebworkNotificationState.read);
    center.raise(entry('k', severity: WebworkNotificationSeverity.urgent));
    expect(center.entries.single.state, WebworkNotificationState.unread);
    expect(center.entries, hasLength(1));
  });

  test('N3: resolve, dismiss, Clear done, Mark all read, the unread count', () {
    final center = WebworkNotificationCenter(clock: () => t0);
    center
      ..raise(entry('a'))
      ..raise(entry('b', origin: WebworkNotificationOrigin.derived))
      ..raise(entry('c'));
    expect(center.unreadCount, 3);

    expect(center.resolve('a'), isTrue);
    expect(center.entryFor('a')?.state, WebworkNotificationState.done);
    expect(center.history.single.dedupeKey, 'a');

    center.dismiss('b');
    expect(center.entryFor('b'), isNull);
    expect(
      center.raise(entry('b', origin: WebworkNotificationOrigin.derived)),
      isNull,
      reason: 'a dismissed condition stays hidden',
    );
    center.resolve('b');
    expect(center.raise(entry('b')), isNotNull, reason: 'resolved: again');

    center.markAllRead();
    expect(center.unreadCount, 0);
    center.clearDone();
    expect(center.entries.map((e) => e.dedupeKey), unorderedEquals(['b', 'c']));
  });

  test('N4: Needs you is unread and important or urgent', () {
    expect(entry('i').needsYou, isFalse);
    expect(
      entry('u', severity: WebworkNotificationSeverity.important).needsYou,
      isTrue,
    );
    expect(
      entry(
        'r',
        severity: WebworkNotificationSeverity.urgent,
      ).copyWith(state: WebworkNotificationState.read).needsYou,
      isFalse,
    );
    expect(
      entry(
        'd',
        kind: WebworkNotificationKind.aiDecisionPending,
      ).copyWith(state: WebworkNotificationState.read).needsYou,
      isTrue,
    );
  });

  test('N5: a source off for the panel raises nothing', () {
    final settings = WebworkNotificationSettings.decode('''
sources:
  sync: {panel: false, system: true}
''');
    final center = WebworkNotificationCenter(settings: () => settings);
    expect(center.raise(entry('k')), isNull);
    expect(
      center.raise(entry('t', kind: WebworkNotificationKind.teamAnnotation)),
      isNotNull,
    );
  });

  test('N6: the history is bounded and kept without encrypted documents\' '
      'entries', () async {
    final settings = WebworkNotificationSettings.decode('''
history: {days: 7, entries: 3}
''');
    final medium = TomMemoryBundleMedium();
    final center = WebworkNotificationCenter(
      settings: () => settings,
      clock: () => t0,
      historyStore: WebworkMediumNotificationHistory(medium),
    );
    for (var i = 0; i < 5; i++) {
      center
        ..raise(entry('e$i', at: t0.subtract(Duration(hours: i))))
        ..resolve('e$i');
    }
    center
      ..raise(entry('old', at: t0.subtract(const Duration(days: 8))))
      ..resolve('old')
      ..raise(entry('vault', locator: 'mem:/w/v.webwork.kdbx'))
      ..resolve('vault');
    expect(
      center.history.map((e) => e.dedupeKey),
      unorderedEquals(['vault', 'e0', 'e1']),
    );
    await Future<void>.delayed(Duration.zero);

    final next = WebworkNotificationCenter(
      settings: () => settings,
      clock: () => t0,
      historyStore: WebworkMediumNotificationHistory(medium),
    );
    await next.loadHistory();
    expect(
      next.history.map((e) => e.dedupeKey),
      isNot(contains('vault')),
      reason: 'about an encrypted document: memory only',
    );
    expect(next.history.first.kind, WebworkNotificationKind.syncConflict);
  });

  test('N7: the settings group round-trips, writes only what differs, and '
      'refuses what it cannot read', () {
    expect(WebworkNotificationSettings.defaults.encode(), '');
    final settings = WebworkNotificationSettings.decode('''
sources:
  team: {panel: true, system: false}
snoozeSteps: [10m, 2h, tomorrow]
dateOnlyTime: "08:30"
quietHours: {from: "22:00", to: "07:00"}
lists: {groceries: false}
history: {days: 10, entries: 100}
''');
    expect(
      settings.sourceSetting(WebworkNotificationSource.team).system,
      isFalse,
    );
    expect(settings.dateOnlyTime, 8 * 60 + 30);
    expect(settings.quietHours!.covers(DateTime(2026, 1, 1, 23)), isTrue);
    expect(settings.quietHours!.covers(DateTime(2026, 1, 1, 12)), isFalse);
    expect(settings.rings('groceries'), isFalse);
    expect(settings.rings('work'), isTrue);
    expect(WebworkNotificationSettings.decode(settings.encode()), settings);
    for (final bad in [
      'unknown: 1',
      'sources: {mail: {panel: true}}',
      'snoozeSteps: [soon]',
      'dateOnlyTime: "25:00"',
      'history: {days: 0}',
    ]) {
      expect(
        () => WebworkNotificationSettings.decode(bad),
        throwsA(isA<WebworkFormatException>()),
        reason: bad,
      );
    }
  });
}
