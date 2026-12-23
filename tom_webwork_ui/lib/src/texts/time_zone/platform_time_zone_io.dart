/// The zone id the operating system names, on a desktop or a phone.
library;

import 'dart:io';

/// The IANA id the system names, or null when it names none: `TZ`, then the
/// target of `/etc/localtime` (`…/zoneinfo/Europe/Zurich`), then
/// `/etc/timezone`. Windows names its zones otherwise and answers null.
String? webworkPlatformTimeZoneId() {
  final env = Platform.environment['TZ']?.trim();
  if (env != null && env.isNotEmpty) {
    return env.startsWith(':') ? env.substring(1) : env;
  }
  if (!Platform.isMacOS && !Platform.isLinux && !Platform.isAndroid) {
    return null;
  }
  try {
    final target = Link('/etc/localtime').targetSync();
    const marker = 'zoneinfo/';
    final at = target.indexOf(marker);
    if (at >= 0) return target.substring(at + marker.length);
  } on FileSystemException {
    // Not a link, or not there: the next source.
  }
  try {
    final named = File('/etc/timezone').readAsStringSync().trim();
    if (named.isNotEmpty) return named;
  } on FileSystemException {
    // Not there: the system names no zone.
  }
  return null;
}
