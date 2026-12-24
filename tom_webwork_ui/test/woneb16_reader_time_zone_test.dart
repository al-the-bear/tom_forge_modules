/// webwork 05d_woneb16 — the reader's time zone a root sets before its first
/// widget (Tom Core's `tomSetReaderTimeZone`, whose detection Tom Core tests):
/// the device's, so a time a text formats reads as Dart's local time and as
/// the calendar (`CalendarClock.system`) reads its days.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomResourceContext, tomSetReaderTimeZone;
import 'package:tom_core_storage/tom_core_storage.dart' show TomRateLimitKind;
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// [instant] as the device's wall clock shows it, `HH:mm`.
String _localHm(DateTime instant) {
  final local = instant.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

void main() {
  tearDown(() => TomResourceContext.setTimeZone(null));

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
      await tomSetReaderTimeZone();
      final line = webworkSyncPresentationForDocument(status());
      expect(line.label, 'Paused until ${_localHm(at)}');
      expect(line.tooltip, contains('Last synced ${_localHm(at)}'));
    });

    test(
      'WONEB16-5: set to a named zone, the sync line shows its time',
      () async {
        await tomSetReaderTimeZone('Asia/Kolkata');
        expect(
          webworkSyncPresentationForDocument(status()).label,
          'Paused until 19:50',
        );
      },
    );
  });
}
