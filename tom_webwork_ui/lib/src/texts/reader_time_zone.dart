/// The reader's time zone a composition root sets before its first widget
/// (the workspace guideline i18n.md: a text shows a date or a time in the
/// reader's zone, `TomResourceContext.setTimeZone`, else UTC).
///
/// The zone is the device's: the one whose wall clock Dart's local time
/// reads, which is also the one `CalendarClock.system` draws the calendar in
/// (D9 §3.2), so a time in a text and a time in the calendar agree.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomResourceContext, TomTimezone, tomSetupTimezones;

import 'time_zone/platform_time_zone_io.dart'
    if (dart.library.js_interop) 'time_zone/platform_time_zone_web.dart'
    as platform;

/// The IANA id of the device's zone.
///
/// [platformId] (default: the id the system names — the browser's, `TZ`,
/// `/etc/localtime`) is taken when the time-zone database knows it and its
/// offsets agree with Dart's local time now and half a year from [now], so
/// daylight saving counts too. Otherwise — Windows names its zones
/// otherwise, a stale `TZ` — the first zone the database holds with the same
/// two offsets. `UTC` when none matches.
String webworkDeviceTimeZone({
  String? Function() platformId = platform.webworkPlatformTimeZoneId,
  DateTime? now,
}) {
  final instants = _sampleInstants(now ?? DateTime.now());
  final named = TomResourceContext.knownTimeZone(platformId());
  if (named != null) {
    final zone = TomTimezone.fromName(named);
    if (zone != null && _agrees(zone, instants)) return named;
  }
  final first = instants.first;
  for (final zone in TomTimezone.allWithOffsetOn(
    first.timeZoneOffset.inMinutes,
    first.toUtc(),
  )) {
    if (_agrees(zone, instants)) return zone.timezone;
  }
  return 'UTC';
}

/// Sets the reader's zone to [id], by default the device's
/// ([webworkDeviceTimeZone]): what a root awaits beside its text install,
/// before its first widget.
///
/// The time-zone database is set up first (`tomSetupTimezones`): embedded
/// on a desktop or a phone, fetched in a browser, where no zone — the
/// reader's, nor a text's `zone:` — can be read before it has arrived.
Future<void> webworkSetReaderTimeZone([String? id]) async {
  await tomSetupTimezones();
  TomResourceContext.setTimeZone(id ?? webworkDeviceTimeZone());
}

/// [now] and half a year later, as local times.
List<DateTime> _sampleInstants(DateTime now) {
  final local = now.toLocal();
  return [local, DateTime(local.year, local.month + 6, local.day, 12)];
}

/// Whether [zone] has Dart's local offset at each of [instants].
bool _agrees(TomTimezone zone, List<DateTime> instants) => instants.every(
  (instant) =>
      zone.getUtcOffsetOn(instant.toUtc()) == instant.timeZoneOffset.inMinutes,
);
