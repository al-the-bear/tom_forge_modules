/// The D3 §1.2 `notifications` settings group (D4 §2.10): per source whether
/// it shows in the right panel and raises system notifications, the snooze
/// steps, the time a date-only reminder rings, the alerts an appointment
/// without its own comes with, quiet hours, per list whether it rings, and
/// the bound of the device-local history.
///
/// Roaming — quiet hours and which lists ring are the person's, not the
/// machine's — and never document state. A consumer of the settings store
/// like every group (seam S23), bound in `settings_groups.dart`; written only
/// where it differs from the defaults.
library;

import 'package:meta/meta.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart'
    show CalendarAlertLead;
import 'package:yaml/yaml.dart' as yaml;

import '../model/errors.dart';
import '../notifications/notification.dart';

/// Whether a source shows in the right panel and raises system
/// notifications.
@immutable
class WebworkNotificationSourceSetting {
  const WebworkNotificationSourceSetting({
    this.panel = true,
    this.system = true,
  });

  final bool panel;
  final bool system;

  bool get isDefault => panel && system;

  @override
  bool operator ==(Object other) =>
      other is WebworkNotificationSourceSetting &&
      other.panel == panel &&
      other.system == system;

  @override
  int get hashCode => Object.hash(panel, system);
}

/// A daily span in which no system notification rings (the panel still
/// lists the entry): `HH:MM` to `HH:MM`, across midnight when [to] is
/// earlier than [from].
@immutable
class WebworkQuietHours {
  const WebworkQuietHours({required this.from, required this.to});

  /// Minutes after midnight.
  final int from;
  final int to;

  /// Whether the time of day of [at] falls inside.
  bool covers(DateTime at) {
    final minute = at.hour * 60 + at.minute;
    return from <= to
        ? minute >= from && minute < to
        : minute >= from || minute < to;
  }

  @override
  bool operator ==(Object other) =>
      other is WebworkQuietHours && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

@immutable
class WebworkNotificationSettings {
  const WebworkNotificationSettings({
    this.sources = const {},
    this.snoozeSteps = defaultSnoozeSteps,
    this.dateOnlyTime = defaultDateOnlyTime,
    this.appointmentAlerts = defaultAppointmentAlerts,
    this.quietHours,
    this.lists = const {},
    this.historyDays = defaultHistoryDays,
    this.historyEntries = defaultHistoryEntries,
  });

  static const groupName = 'notifications';

  static const defaults = WebworkNotificationSettings();

  /// `5m`, `1h`, `tomorrow`: what a snooze offers (D4 §2.10).
  static const defaultSnoozeSteps = ['5m', '1h', 'tomorrow'];

  /// Minutes after midnight a date-only reminder rings: 09:00.
  static const defaultDateOnlyTime = 9 * 60;

  /// The alerts of an appointment that carries none of its own: one, 10
  /// minutes before (D9 §2).
  static const defaultAppointmentAlerts = ['10m'];

  static const defaultHistoryDays = 30;
  static const defaultHistoryEntries = 500;

  /// The sources that differ from on/on; absent: on in the panel and on as
  /// a system notification.
  final Map<WebworkNotificationSource, WebworkNotificationSourceSetting>
  sources;

  /// Each `<n>m`, `<n>h`, `<n>d` or `tomorrow`.
  final List<String> snoozeSteps;

  /// Minutes after midnight.
  final int dateOnlyTime;

  /// How long before an appointment its alerts come when it carries none of
  /// its own (`alerts` absent, D9 §2): each `<n>m`, `<n>h` or `<n>d`, at
  /// most [CalendarAlertLead.maxAlerts], soonest first; empty rings none.
  final List<String> appointmentAlerts;

  /// [appointmentAlerts] as leads.
  List<CalendarAlertLead> get appointmentAlertLeads => [
    for (final a in appointmentAlerts) CalendarAlertLead.parse(a),
  ];

  /// Null: no quiet hours.
  final WebworkQuietHours? quietHours;

  /// Per list (a todo or reminder list, by its id) whether its reminders
  /// ring; absent: yes.
  final Map<String, bool> lists;

  final int historyDays;
  final int historyEntries;

  /// How long a snooze of [step] (`<n>m`, `<n>h`, `<n>d`, `tomorrow`)
  /// waits from [now]; `tomorrow` is the next day at [dateOnlyTime] (09:00
  /// by default). Null for what is no step.
  static Duration? snoozeDelay(
    String step,
    DateTime now, {
    int dateOnlyTime = defaultDateOnlyTime,
  }) {
    if (step == 'tomorrow') {
      final next = DateTime(
        now.year,
        now.month,
        now.day + 1,
      ).add(Duration(minutes: dateOnlyTime));
      return next.difference(now);
    }
    final match = RegExp(r'^(\d+)([mhd])$').firstMatch(step);
    if (match == null) return null;
    final n = int.parse(match.group(1)!);
    return switch (match.group(2)) {
      'm' => Duration(minutes: n),
      'h' => Duration(hours: n),
      _ => Duration(days: n),
    };
  }

  /// How [source] is set.
  @visibleForTesting
  WebworkNotificationSourceSetting sourceSetting(
    WebworkNotificationSource source,
  ) => sources[source] ?? const WebworkNotificationSourceSetting();

  /// Whether entries of [source] show in the right panel.
  bool showsInPanel(WebworkNotificationSource source) =>
      sourceSetting(source).panel;

  /// Whether the list [listId] rings.
  @visibleForTesting
  bool rings(String listId) => lists[listId] ?? true;

  bool get isDefault => toMap().isEmpty;

  static const _keySources = 'sources';
  static const _keySnooze = 'snoozeSteps';
  static const _keyDateOnly = 'dateOnlyTime';
  static const _keyAlerts = 'appointmentAlerts';
  static const _keyQuiet = 'quietHours';
  static const _keyLists = 'lists';
  static const _keyHistory = 'history';
  static const _keys = {
    _keySources,
    _keySnooze,
    _keyDateOnly,
    _keyAlerts,
    _keyQuiet,
    _keyLists,
    _keyHistory,
  };

  static final _step = RegExp(r'^(\d+[mhd]|tomorrow)$');
  static final _clock = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  /// Parses a `webwork.content` fragment. A null or blank fragment is
  /// [defaults].
  factory WebworkNotificationSettings.decode(
    String? fragment, {
    String? location,
  }) {
    if (fragment == null || fragment.trim().isEmpty) return defaults;
    final decoded = tomYamlToPlain(yaml.loadYaml(fragment));
    if (decoded == null) return defaults;
    if (decoded is! Map) {
      throw WebworkFormatException(
        'the notifications settings fragment must be a mapping, found '
        '${decoded.runtimeType}',
        location: location,
      );
    }
    return WebworkNotificationSettings.fromMap(
      decoded.cast<String, Object?>(),
      location: location,
    );
  }

  /// Refuses an unknown key and a value of the wrong shape: a setting read
  /// as something else is a setting nobody can trust.
  factory WebworkNotificationSettings.fromMap(
    Map<String, Object?> raw, {
    String? location,
  }) {
    for (final key in raw.keys) {
      if (!_keys.contains(key)) {
        throw WebworkFormatException(
          'notifications.$key is not a setting',
          location: location,
        );
      }
    }
    final sources =
        <WebworkNotificationSource, WebworkNotificationSourceSetting>{};
    final rawSources = raw[_keySources];
    if (rawSources != null) {
      if (rawSources is! Map) {
        throw WebworkFormatException(
          'notifications.sources must be a mapping',
          location: location,
        );
      }
      for (final entry in rawSources.entries) {
        final source = WebworkNotificationSource.values
            .where((s) => s.name == entry.key)
            .firstOrNull;
        final value = entry.value;
        if (source == null) {
          throw WebworkFormatException(
            'notifications.sources.${entry.key} is not a source',
            location: location,
          );
        }
        if (value is! Map) {
          throw WebworkFormatException(
            'notifications.sources.${entry.key} must be a mapping',
            location: location,
          );
        }
        final panel = value['panel'] ?? true;
        final system = value['system'] ?? true;
        if (panel is! bool || system is! bool) {
          throw WebworkFormatException(
            'notifications.sources.${entry.key} takes panel and system as booleans',
            location: location,
          );
        }
        final setting = WebworkNotificationSourceSetting(
          panel: panel,
          system: system,
        );
        if (!setting.isDefault) sources[source] = setting;
      }
    }
    var steps = defaultSnoozeSteps;
    final rawSteps = raw[_keySnooze];
    if (rawSteps != null) {
      if (rawSteps is! List || rawSteps.isEmpty) {
        throw WebworkFormatException(
          'notifications.snoozeSteps must be a list of steps',
          location: location,
        );
      }
      steps = [
        for (final s in rawSteps)
          if (s is String && _step.hasMatch(s))
            s
          else
            throw WebworkFormatException(
              'notifications.snoozeSteps holds "$s", which is no step',
              location: location,
            ),
      ];
    }
    int clock(Object? value, String what) {
      final match = value is String ? _clock.firstMatch(value) : null;
      if (match == null) {
        throw WebworkFormatException(
          'notifications.$what must be a time HH:MM',
          location: location,
        );
      }
      return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
    }

    var alerts = defaultAppointmentAlerts;
    final rawAlerts = raw[_keyAlerts];
    if (rawAlerts != null) {
      final leads = rawAlerts is List
          ? [for (final a in rawAlerts) CalendarAlertLead.tryParse('$a')]
          : null;
      if (leads == null ||
          leads.contains(null) ||
          leads.length > CalendarAlertLead.maxAlerts) {
        throw WebworkFormatException(
          'notifications.appointmentAlerts must be a list of at most '
          '${CalendarAlertLead.maxAlerts} leads <n>m, <n>h or <n>d',
          location: location,
        );
      }
      alerts = [
        for (final lead in CalendarAlertLead.canonical(leads.nonNulls))
          lead.encode(),
      ];
    }
    final rawDateOnly = raw[_keyDateOnly];
    final dateOnly = rawDateOnly == null
        ? defaultDateOnlyTime
        : clock(rawDateOnly, 'dateOnlyTime');
    WebworkQuietHours? quiet;
    final rawQuiet = raw[_keyQuiet];
    if (rawQuiet != null) {
      if (rawQuiet is! Map) {
        throw WebworkFormatException(
          'notifications.quietHours must be a mapping',
          location: location,
        );
      }
      quiet = WebworkQuietHours(
        from: clock(rawQuiet['from'], 'quietHours.from'),
        to: clock(rawQuiet['to'], 'quietHours.to'),
      );
    }
    final lists = <String, bool>{};
    final rawLists = raw[_keyLists];
    if (rawLists != null) {
      if (rawLists is! Map) {
        throw WebworkFormatException(
          'notifications.lists must be a mapping',
          location: location,
        );
      }
      for (final entry in rawLists.entries) {
        if (entry.value is! bool) {
          throw WebworkFormatException(
            'notifications.lists.${entry.key} must be a boolean',
            location: location,
          );
        }
        if (entry.value == false) lists['${entry.key}'] = false;
      }
    }
    var days = defaultHistoryDays;
    var entries = defaultHistoryEntries;
    final rawHistory = raw[_keyHistory];
    if (rawHistory != null) {
      if (rawHistory is! Map) {
        throw WebworkFormatException(
          'notifications.history must be a mapping',
          location: location,
        );
      }
      final d = rawHistory['days'] ?? days;
      final e = rawHistory['entries'] ?? entries;
      if (d is! int || d < 1 || e is! int || e < 1) {
        throw WebworkFormatException(
          'notifications.history takes days and entries as positive numbers',
          location: location,
        );
      }
      days = d;
      entries = e;
    }
    return WebworkNotificationSettings(
      sources: Map.unmodifiable(sources),
      snoozeSteps: List.unmodifiable(steps),
      dateOnlyTime: dateOnly,
      appointmentAlerts: List.unmodifiable(alerts),
      quietHours: quiet,
      lists: Map.unmodifiable(lists),
      historyDays: days,
      historyEntries: entries,
    );
  }

  static String _hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  /// Only what differs from the defaults; the defaults are the empty map.
  Map<String, Object?> toMap() => {
    if (sources.isNotEmpty)
      _keySources: {
        for (final entry in sources.entries)
          if (!entry.value.isDefault)
            entry.key.name: {
              'panel': entry.value.panel,
              'system': entry.value.system,
            },
      },
    if (!_sameList(snoozeSteps, defaultSnoozeSteps))
      _keySnooze: [...snoozeSteps],
    if (dateOnlyTime != defaultDateOnlyTime) _keyDateOnly: _hhmm(dateOnlyTime),
    if (!_sameList(appointmentAlerts, defaultAppointmentAlerts))
      _keyAlerts: [...appointmentAlerts],
    if (quietHours case final q?)
      _keyQuiet: {'from': _hhmm(q.from), 'to': _hhmm(q.to)},
    if (lists.isNotEmpty) _keyLists: {...lists},
    if (historyDays != defaultHistoryDays ||
        historyEntries != defaultHistoryEntries)
      _keyHistory: {'days': historyDays, 'entries': historyEntries},
  };

  /// The fragment; an all-defaults value is the empty string, which the store
  /// keeps as *no entry*.
  String encode() {
    final map = toMap();
    return map.isEmpty ? '' : tomEmitCanonicalFragment(map);
  }

  static bool _sameList(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  @override
  bool operator ==(Object other) =>
      other is WebworkNotificationSettings && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}
