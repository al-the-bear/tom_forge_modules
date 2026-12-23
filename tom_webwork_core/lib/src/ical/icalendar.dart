/// Webwork's iCalendar dialect (D9 §6.1 export / §6.2 import, D16 §4.2).
///
/// The codec — RFC 5545 parsing and writing, the warnings report, override
/// detachment — is `tom_calendar_model`'s [ICalendarCodec]. What is Webwork's
/// is its name on the wire (the `PRODID`, and `X-WEBWORK-` for the extension
/// properties: `X-WEBWORK-SECTION` is the section a component belongs to) and
/// its todo model: a `VTODO` is a [CalendarTask], and this maps a
/// [TomItem] onto one and back.
library;

import 'package:meta/meta.dart';
import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import '../model/user_message.dart';

/// One exported/imported VTODO: a todo plus the section it belongs to
/// (D16 §4.2).
class WebworkICalTodo {
  final TomItem todo;
  final String? sectionId;

  const WebworkICalTodo({required this.todo, this.sectionId});

  @override
  bool operator ==(Object other) =>
      other is WebworkICalTodo &&
      other.todo == todo &&
      other.sectionId == sectionId;

  @override
  int get hashCode => Object.hash(todo, sectionId);

  @override
  String toString() => 'WebworkICalTodo($todo @$sectionId)';
}

/// The result of decoding an `.ics` document (D9 §6.2): its events, its
/// `VTODO`s as Webwork todos, and every warning.
class WebworkICalImport {
  /// Each event's anchor is the section it belongs to.
  final List<ICalendarEvent> events;
  final List<WebworkICalTodo> todos;

  /// Everything the import reinterpreted or discarded, deduplicated.
  final List<ICalendarWarning> warnings;

  /// `RECURRENCE-ID` overrides whose series was **not** in the file; the
  /// import plan adds them to the series the target section holds.
  final List<ICalendarDetachedOccurrence> detachedOccurrences;

  /// Whether Webwork wrote the file. Such a file states every field Webwork
  /// keeps, so an import takes its todos as they are; a todo from another
  /// calendar is one the import creates (D8 §2.1).
  final bool writtenByWebwork;

  const WebworkICalImport({
    this.events = const [],
    this.todos = const [],
    this.warnings = const [],
    this.detachedOccurrences = const [],
    this.writtenByWebwork = false,
  });
}

/// Encoder/decoder between Webwork's appointments and todos and an `.ics`
/// document.
class WebworkICalendarCodec {
  const WebworkICalendarCodec();

  @visibleForTesting
  static const String prodId = '-//Webwork//tom_webwork_core//EN';

  /// The prefix of Webwork's extension properties.
  static const String _extensionPrefix = 'X-WEBWORK';

  static const _codec = ICalendarCodec(
    prodId: prodId,
    extensionPrefix: _extensionPrefix,
  );

  /// Encodes [events] and [todos] as one VCALENDAR document.
  ///
  /// [dtStamp] becomes every component's required `DTSTAMP`. It defaults to
  /// the Unix epoch so output is deterministic; pass `DateTime.now()` when
  /// exporting for real interchange.
  String encode({
    List<ICalendarEvent> events = const [],
    List<WebworkICalTodo> todos = const [],
    DateTime? dtStamp,
  }) => _codec.encode(
    events: events,
    tasks: [
      for (final entry in todos)
        ICalendarTask(task: _taskOf(entry.todo), anchor: entry.sectionId),
    ],
    dtStamp: dtStamp,
  );

  /// Decodes the VEVENTs and VTODOs of an `.ics` document. Never throws on
  /// foreign input: an unusable component is skipped and reported.
  WebworkICalImport decode(String ics) {
    final decoded = _codec.decode(ics);
    final warnings = [...decoded.warnings];
    return WebworkICalImport(
      events: decoded.events,
      todos: [
        for (final entry in decoded.tasks)
          WebworkICalTodo(
            todo: _todoOf(entry.task, warnings),
            sectionId: entry.anchor,
          ),
      ],
      warnings: warnings,
      detachedOccurrences: decoded.detachedOccurrences,
      writtenByWebwork: decoded.writtenByProducer,
    );
  }

  // --- the todo mapping (D16 §4.2, D9 §6.3) ---------------------------------

  /// The fields a VTODO's own properties carry exactly; everything else of a
  /// todo travels in `X-WEBWORK-FIELDS`, which an import of Webwork's own
  /// file lays over what the properties say (D9 §6.3, 05a_woneb5).
  ///
  /// Repetition, reminders, the start and the flag are written as standard
  /// properties for other programs *and* kept in `X-WEBWORK-FIELDS`: the
  /// standard form loses the offsets of a reminder's moments and a
  /// `before`/`time` pair's split, and a Webwork copy has to get them back.
  /// The status is not: a status RFC 5545 has no form for imports as
  /// `not-started` (D8 §2.1), and an item between repetitions comes back as
  /// its next repetition.
  static const _carriedFields = {
    'id',
    'title',
    'description',
    'status',
    'priority',
    'due',
    'estimate',
    'tags',
    'dependencies',
  };

  static CalendarTask _taskOf(TomItem todo) {
    final map = todo.toMap();
    final repeat = todo.repeat;
    // Between repetitions the series has moved forward: the task is due at
    // `next_repeat` (D9 §6.3, "Between repetitions").
    final waiting =
        todo.status == TomTodoStatus.waitingForRepeat &&
        todo.nextRepeat != null;
    final due = waiting ? _dateOf(todo.nextRepeat!) ?? todo.due : todo.due;
    final extra = {
      for (final entry in map.entries)
        // A waiting item is exported as its next repetition: the moment it
        // waited for is now its due date (D9 §6.3).
        if (!_carriedFields.contains(entry.key) &&
            !(waiting && entry.key == 'next_repeat'))
          entry.key: entry.value,
    };
    final rrule = repeat?.toRRule();
    final dueTime = due == null ? null : repeat?.time;
    return CalendarTask(
      id: todo.id,
      title: todo.headline,
      description: todo.description,
      status: _statusToWire(todo.status),
      priority: todo.priority == null ? null : _priorityToWire(todo.priority!),
      due: due,
      dueTime: dueTime,
      start: todo.start,
      recurrence: rrule,
      repeatCount: todo.repeatCount,
      repeat: repeat != null && rrule == null ? repeat.toPairs() : null,
      remind: todo.remind?.toPairs(),
      flagged: todo.flag,
      alarms: [
        for (final r in todo.reminders)
          ?_alarmOf(r, dueTime: dueTime ?? '00:00'),
      ],
      estimate: todo.estimate,
      tags: todo.tags,
      dependencies: todo.dependencies,
      // The workspace-schema fields (wonetesta5) — blockers, decisions,
      // notes, scope, references, authorship and the dates, the repetition
      // and the reminders — as one JSON value in the schema's own field
      // names, so the export stays lossless and an import of our own file
      // restores them exactly.
      fields: extra.isEmpty ? null : extra,
    );
  }

  /// A reminder as an alarm: `{at}` an instant, `{before, time}` relative to
  /// the due moment ([dueTime] on the due day, `00:00` for a date).
  static CalendarTaskAlarm? _alarmOf(
    TomItemReminder r, {
    required String dueTime,
  }) {
    final acknowledged = _instantOf(r.acknowledged);
    final snoozed = _instantOf(r.snoozedUntil);
    if (r.at != null) {
      final at = _instantOf(r.at);
      if (at == null) return null;
      return CalendarTaskAlarm(
        at: at,
        atText: r.at,
        acknowledged: acknowledged,
        snoozedUntil: snoozed,
      );
    }
    final before = _durationOf(r.before!);
    if (before == null) return null;
    final fromDue = _minutesOf(r.time ?? dueTime) - _minutesOf(dueTime);
    return CalendarTaskAlarm(
      beforeEnd: Duration(minutes: fromDue) - before,
      acknowledged: acknowledged,
      snoozedUntil: snoozed,
    );
  }

  static TomItem _todoOf(CalendarTask task, List<ICalendarWarning> warnings) {
    final standard = _standardMap(task, warnings);
    final fields = task.fields;
    if (fields != null) {
      try {
        return TomItem.fromMap({...standard, ...fields});
      } on Object catch (error) {
        final reason = error is FormatException ? error.message : '$error';
        warnings.add(
          ICalendarWarning(
            kind: ICalendarWarningKind.droppedProperty,
            message: WebworkCoreText(
              'ical.fieldsUnreadableMessage.text',
              params: {
                'property': '$_extensionPrefix-FIELDS',
                'task': task.id,
                'reason': reason,
              },
            ),
          ),
        );
      }
    }
    return TomItem.fromMap(standard);
  }

  /// What a VTODO's own properties say, as an item's stored map: the
  /// mapping another program's task is imported by.
  static Map<String, Object?> _standardMap(
    CalendarTask task,
    List<ICalendarWarning> warnings,
  ) {
    TomTodoRepeat? repeat;
    if (task.repeat != null) {
      repeat = _pairs(task.repeat!, '$_extensionPrefix-REPEAT', task, warnings);
    } else if (task.recurrence != null) {
      repeat = TomTodoRepeat.fromRRule(task.recurrence!, time: task.dueTime);
      if (repeat == null) {
        warnings.add(
          ICalendarWarning(
            kind: ICalendarWarningKind.unsupportedRecurrence,
            uid: task.id,
            message: WebworkCoreText(
              'ical.ruleNotRepeatMessage.text',
              params: {'rule': task.recurrence, 'task': task.id},
            ),
          ),
        );
      }
    }
    final remind = task.remind == null
        ? null
        : _pairs(task.remind!, '$_extensionPrefix-REMIND', task, warnings);
    final reminders = [
      for (final alarm in task.alarms) ?_reminderOf(alarm, task),
      // A timed due on a task that does not repeat rings at that moment.
      if (repeat == null && task.dueTime != null && task.due != null)
        TomItemReminder(at: '${_isoDate(task.due!)}T${task.dueTime}Z'),
    ];
    return {
      'id': task.id,
      'title': task.title,
      'description': ?task.description,
      'status': _statusFromWire(task.status).wire,
      if (task.priority != null)
        'priority': _priorityFromWire(task.priority)!.wire,
      if (task.flagged) 'flag': true,
      if (task.start != null) 'start': _isoDate(task.start!),
      if (task.due != null) 'due': _isoDate(task.due!),
      'estimate': ?task.estimate,
      if (reminders.isNotEmpty)
        'reminders': [for (final r in reminders) r.toMap()],
      if (repeat != null) 'repeat': repeat.toMap(),
      'repeat_count': ?task.repeatCount,
      if (remind != null) 'remind': remind.toMap(),
      if (task.tags.isNotEmpty) 'tags': task.tags,
      if (task.dependencies.isNotEmpty) 'dependencies': task.dependencies,
    };
  }

  static TomTodoRepeat? _pairs(
    String pairs,
    String property,
    CalendarTask task,
    List<ICalendarWarning> warnings,
  ) {
    try {
      return TomTodoRepeat.fromPairs(pairs);
    } on FormatException catch (error) {
      warnings.add(
        ICalendarWarning(
          kind: ICalendarWarningKind.droppedProperty,
          uid: task.id,
          message: WebworkCoreText(
            'ical.fieldsUnreadableMessage.text',
            params: {
              'property': property,
              'task': task.id,
              'reason': error.message,
            },
          ),
        ),
      );
      return null;
    }
  }

  /// An alarm as a reminder. A trigger relative to the due moment is
  /// `{before, time}` — `time` the moment's clock, `before` the whole days
  /// back to the due day; one after the due day, and one relative to the
  /// start, is an `{at}`, the floating moment read as UTC.
  static TomItemReminder? _reminderOf(CalendarTaskAlarm a, CalendarTask task) {
    final acknowledged = _isoOrNull(a.acknowledged);
    final snoozed = _isoOrNull(a.snoozedUntil);
    if (a.at != null) {
      return TomItemReminder(
        at: a.atText ?? _isoInstant(a.at!),
        acknowledged: acknowledged,
        snoozedUntil: snoozed,
      );
    }
    final due = task.due;
    final dueMoment = due?.add(
      Duration(minutes: _minutesOf(task.dueTime ?? '00:00')),
    );
    if (a.beforeEnd != null && dueMoment != null) {
      final moment = dueMoment.add(a.beforeEnd!);
      final days = due!
          .difference(DateTime.utc(moment.year, moment.month, moment.day))
          .inDays;
      if (days >= 0) {
        return TomItemReminder(
          before: days == 0 ? 'PT0S' : 'P${days}D',
          time: _clockOf(moment),
          acknowledged: acknowledged,
          snoozedUntil: snoozed,
        );
      }
      return TomItemReminder(
        at: _isoInstant(moment),
        acknowledged: acknowledged,
        snoozedUntil: snoozed,
      );
    }
    final start = task.recurrence != null ? dueMoment : task.start;
    if (a.afterStart != null && start != null) {
      return TomItemReminder(
        at: _isoInstant(start.add(a.afterStart!)),
        acknowledged: acknowledged,
        snoozedUntil: snoozed,
      );
    }
    return null;
  }

  // --- small value conversions ----------------------------------------------

  /// The date a `yyyy-MM-ddTHH:MM…` moment is written on, as UTC midnight.
  static DateTime? _dateOf(String moment) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(moment);
    if (m == null) return null;
    int g(int i) => int.parse(m.group(i)!);
    return DateTime.utc(g(1), g(2), g(3));
  }

  /// A moment with its offset as a UTC instant; null when it does not read.
  static DateTime? _instantOf(String? text) =>
      text == null ? null : DateTime.tryParse(text)?.toUtc();

  static int _minutesOf(String hhmm) =>
      int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));

  static String _p2(int v) => v.toString().padLeft(2, '0');

  static String _clockOf(DateTime t) => '${_p2(t.hour)}:${_p2(t.minute)}';

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_p2(d.month)}-${_p2(d.day)}';

  static String? _isoOrNull(DateTime? t) => t == null ? null : _isoInstant(t);

  /// `yyyy-MM-ddTHH:MMZ`, the form an item's moments take.
  static String _isoInstant(DateTime t) {
    final u = t.toUtc();
    return '${_isoDate(u)}T${_clockOf(u)}Z';
  }

  static final RegExp _isoDuration = RegExp(
    r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  );

  /// An ISO-8601 duration of weeks, days, hours, minutes and seconds; null
  /// for one with years or months, which have no fixed length.
  static Duration? _durationOf(String text) {
    final m = _isoDuration.firstMatch(text.trim());
    if (m == null || text.trim() == 'P' || text.trim().endsWith('T')) {
      return null;
    }
    int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
    return Duration(
      days: g(1) * 7 + g(2),
      hours: g(3),
      minutes: g(4),
      seconds: g(5),
    );
  }

  static CalendarTaskStatus _statusToWire(
    TomTodoStatus status,
  ) => switch (status) {
    // `blocked`, `decision-needed`, `failed`, `waiting-for-repeat`,
    // `group` (a todo group) and `none` (an item not treated as a todo)
    // have no RFC 5545 form; D16 §4.2 projects them onto NEEDS-ACTION — the next
    // piece of work has not started — and restores the exact level from
    // the connector's correspondence facet. A plain import reads
    // NEEDS-ACTION back as `not-started` (D8 §2.1).
    TomTodoStatus.none ||
    TomTodoStatus.notStarted ||
    TomTodoStatus.blocked ||
    TomTodoStatus.decisionNeeded ||
    TomTodoStatus.failed ||
    TomTodoStatus.waitingForRepeat ||
    TomTodoStatus.group => CalendarTaskStatus.needsAction,
    TomTodoStatus.inProgress => CalendarTaskStatus.inProcess,
    TomTodoStatus.completed => CalendarTaskStatus.completed,
    TomTodoStatus.cancelled => CalendarTaskStatus.cancelled,
  };

  static TomTodoStatus _statusFromWire(CalendarTaskStatus status) =>
      switch (status) {
        CalendarTaskStatus.needsAction => TomTodoStatus.notStarted,
        CalendarTaskStatus.inProcess => TomTodoStatus.inProgress,
        CalendarTaskStatus.completed => TomTodoStatus.completed,
        CalendarTaskStatus.cancelled => TomTodoStatus.cancelled,
      };

  /// The RFC 5545 §3.8.1.9 1–9 scale. The chosen representatives make the
  /// band projection **its own inverse**, so a Webwork→wire→Webwork trip is
  /// lossless without needing a correspondence facet.
  static int _priorityToWire(TomTodoPriority priority) => switch (priority) {
    TomTodoPriority.critical => 1,
    TomTodoPriority.high => 3,
    TomTodoPriority.medium => 5,
    TomTodoPriority.low => 7,
  };

  static TomTodoPriority? _priorityFromWire(int? value) {
    if (value == null) return null;
    if (value <= 2) return TomTodoPriority.critical;
    if (value <= 4) return TomTodoPriority.high;
    if (value == 5) return TomTodoPriority.medium;
    return TomTodoPriority.low;
  }
}
