/// webwork 05d_woneb16 — the reader's time zone a root sets before its first
/// widget: the device's, so a time a text formats reads as Dart's local time
/// and as the calendar (`CalendarClock.system`) reads its days.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomResourceContext, TomTimezone;
import 'package:tom_core_storage/tom_core_storage.dart' show TomRateLimitKind;
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// [instant] as the device's wall clock shows it, `HH:mm`.
String _localHm(DateTime instant) {
  final local = instant.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Whether [id]'s offsets agree with Dart's local time now and in half a
/// year.
bool _agreesWithDevice(String id) {
  final zone = TomTimezone.fromName(id)!;
  final now = DateTime.now();
  return [
    now,
    DateTime(now.year, now.month + 6, now.day, 12),
  ].every((t) => zone.getUtcOffsetOn(t.toUtc()) == t.timeZoneOffset.inMinutes);
}

/// A zone whose offset now is not the device's.
String _otherZone() => DateTime.now().timeZoneOffset.inHours == 14
    ? 'Etc/GMT+12'
    : 'Pacific/Kiritimati';

void main() {
  tearDown(() => TomResourceContext.setTimeZone(null));

  group('WONEB16 the device\'s zone', () {
    test('WONEB16-1: the zone the system names agrees with Dart\'s local '
        'time', () {
      final id = webworkDeviceTimeZone();
      expect(TomResourceContext.knownTimeZone(id), isNotNull, reason: id);
      expect(_agreesWithDevice(id), isTrue, reason: id);
    });

    test('WONEB16-2: an id that disagrees with the device, an unknown one or '
        'none gives way to a zone that agrees', () {
      final named = _otherZone();
      final fromOther = webworkDeviceTimeZone(platformId: () => named);
      expect(fromOther, isNot(named));
      expect(_agreesWithDevice(fromOther), isTrue, reason: fromOther);
      for (final id in const ['Mars/Olympus', null]) {
        final zone = webworkDeviceTimeZone(platformId: () => id);
        expect(_agreesWithDevice(zone), isTrue, reason: '$id → $zone');
      }
    });

    test('WONEB16-3: an id that agrees is taken as named', () {
      final id = webworkDeviceTimeZone();
      expect(webworkDeviceTimeZone(platformId: () => id), id);
    });
  });

  group('WONEB16 a formatted time reads in the reader\'s zone', () {
    final at = DateTime.utc(2026, 1, 15, 14, 20);
    TomSyncStatus status() => TomSyncStatus(
      locator: 'a.webwork',
      state: TomSyncState.clean,
      pendingCount: 0,
      conflicts: const [],
      offline: false,
      lastSyncedAt: at,
      lastError: null,
      rateLimitedUntil: at,
      rateLimitKind: TomRateLimitKind.quota,
    );

    test('WONEB16-4: set to the device\'s zone, the sync line shows the '
        'device\'s local time', () async {
      await webworkSetReaderTimeZone();
      final line = webworkSyncPresentationForDocument(status());
      expect(line.label, 'Paused until ${_localHm(at)}');
      expect(line.tooltip, contains('Last synced ${_localHm(at)}'));
    });

    test(
      'WONEB16-5: set to a named zone, the sync line shows its time',
      () async {
        await webworkSetReaderTimeZone('Asia/Kolkata');
        expect(
          webworkSyncPresentationForDocument(status()).label,
          'Paused until 19:50',
        );
      },
    );
  });
}
