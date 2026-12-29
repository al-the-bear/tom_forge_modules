/// System notifications (D4 §2.10, "Outside the window"): the reminders and
/// appointments of the Notifications section also ring through the
/// platform's notifications — on the desktop the operating system's, in the
/// browser the Notification API while a Webwork tab is open and the user
/// allows it. The panel lists them in every case.
///
/// The shell owns what rings and what an action does; the plugin that
/// delivers it is the composition root's ([WebworkSystemNotifier]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import 'notifications_panel.dart' show webworkOpenAnchorNow;

/// Whether system notifications may be shown.
enum WebworkSystemPermission {
  /// They may.
  granted,

  /// The user refused; only the platform's settings change that.
  denied,

  /// Not asked yet: a browser asks only from a click (the panel's button).
  prompt,

  /// This platform or browser has none.
  unsupported,
}

/// One action button of a system notification.
@immutable
class WebworkSystemNotificationAction {
  const WebworkSystemNotificationAction(this.id, this.label);

  /// What comes back in the response: `complete`, `snooze:<index>`, `open`,
  /// `dismiss`.
  final String id;
  final String label;
}

/// The action set of one kind of notification. A platform that fixes its
/// actions when it starts (Apple's categories) registers these once.
@immutable
class WebworkSystemNotificationCategory {
  const WebworkSystemNotificationCategory(this.id, this.actions);

  /// `reminder` or `appointment`.
  final String id;
  final List<WebworkSystemNotificationAction> actions;
}

/// One notification to show.
@immutable
class WebworkSystemNotificationRequest {
  const WebworkSystemNotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.payload,
  });

  /// The platform's id: stable per entry, so showing it again replaces it.
  final int id;
  final String title;
  final String body;

  /// The [WebworkSystemNotificationCategory] whose actions it carries.
  final WebworkSystemNotificationCategory category;

  /// The entry's `dedupeKey`, handed back with the response.
  final String payload;
}

/// What the user did with a notification: its [payload] and the action
/// chosen, null for a click on the notification itself.
typedef WebworkSystemNotificationResponse = void Function(
  String payload,
  String? actionId,
);

/// The platform's notifications, bound by the composition root.
abstract interface class WebworkSystemNotifier {
  /// Prepares the platform with the [categories]; [onResponse] receives every
  /// click and action. Answers the permission as it is then.
  Future<WebworkSystemPermission> start({
    required List<WebworkSystemNotificationCategory> categories,
    required WebworkSystemNotificationResponse onResponse,
  });

  /// Asks the user; in a browser only from a click.
  Future<WebworkSystemPermission> requestPermission();

  Future<void> show(WebworkSystemNotificationRequest request);

  Future<void> cancel(int id);
}

/// The labels a notifier asks for when it is built: the default action
/// (the shell's Open) and the name of the channel the platform lists them
/// under.
({String open, String channel}) webworkSystemNotifierLabels() {
  final texts = ForgeTextScope(webworkUiScope());
  return (
    open: texts.text('actions.openNotificationAction.label'),
    channel: texts.text('notifications.systemChannelText.label'),
  );
}

/// The category ids.
abstract final class WebworkSystemCategories {
  static const reminder = 'reminder';
  static const appointment = 'appointment';
}

/// Rings the Notifications section's reminders and appointments through
/// [notifier], and carries out what the user chooses there. Built by
/// [WebworkAppState.bindSystemNotifier].
class WebworkSystemNotifications {
  WebworkSystemNotifications(this.app, this.notifier);

  final WebworkAppState app;
  final WebworkSystemNotifier notifier;

  /// The permission as last known; the panel offers to ask while it is
  /// [WebworkSystemPermission.prompt].
  final ValueNotifier<WebworkSystemPermission> permission = ValueNotifier(
    WebworkSystemPermission.unsupported,
  );

  StreamSubscription<WebworkNotificationChange>? _changes;
  final Map<String, int> _shown = {};
  bool _disposed = false;

  ForgeTextScope get _texts => ForgeTextScope(webworkUiScope());

  /// The snooze steps the actions were built with: Apple's categories are
  /// fixed when the app starts, so an index keeps its step until a restart.
  late final List<String> _steps = List.of(
    app.notificationSettings.value.snoozeSteps,
  );

  /// Registers the action sets and starts following the center.
  Future<void> start() async {
    final answered = await notifier.start(
      categories: categories(),
      onResponse: respond,
    );
    if (_disposed) return;
    permission.value = answered;
    _changes = app.notifications.changes.listen(_onChange);
  }

  /// Asks for the permission (the panel's button).
  Future<void> requestPermission() async {
    final answered = await notifier.requestPermission();
    if (!_disposed) permission.value = answered;
  }

  /// The action sets: a reminder's Complete, its snooze steps and Open; an
  /// appointment's snooze steps, Open and Dismiss. An action the user's
  /// grade does not let run is left out: a notification shows no disabled
  /// button.
  List<WebworkSystemNotificationCategory> categories() {
    final texts = _texts;
    WebworkSystemNotificationAction? action(
      String id,
      String element,
      String label,
    ) => texts.auth(element).isInteractive
        ? WebworkSystemNotificationAction(id, label)
        : null;
    final snoozes = texts.auth('actions.snoozeAction').isInteractive
        ? [
            for (final (i, step) in _steps.indexed)
              WebworkSystemNotificationAction(
                'snooze:$i',
                step == 'tomorrow'
                    ? texts.text('notifications.snoozeTomorrowText.label')
                    : texts.text(
                        'notifications.snoozeForText.label',
                        params: {'step': step},
                      ),
              ),
          ]
        : const <WebworkSystemNotificationAction>[];
    final open = action(
      'open',
      'actions.openNotificationAction',
      texts.text('actions.openNotificationAction.label'),
    );
    return [
      WebworkSystemNotificationCategory(WebworkSystemCategories.reminder, [
        ?action(
          'complete',
          'actions.completeReminderAction',
          texts.text('actions.completeReminderAction.label'),
        ),
        ...snoozes,
        ?open,
      ]),
      WebworkSystemNotificationCategory(WebworkSystemCategories.appointment, [
        ...snoozes,
        ?open,
        ?action(
          'dismiss',
          'actions.dismissNotificationAction',
          texts.text('actions.dismissNotificationAction.label'),
        ),
      ]),
    ];
  }

  /// The platform id of [dedupeKey]: stable across runs, 31 bits.
  static int idOf(String dedupeKey) {
    var hash = 0x811c9dc5;
    for (final unit in dedupeKey.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  void _onChange(WebworkNotificationChange change) {
    final entry = change.entry;
    if (!entry.isOpen) {
      final id = _shown.remove(entry.dedupeKey);
      // The grouped notification goes once none of its reminders is open.
      if (id != null && !_shown.containsValue(id)) {
        unawaited(notifier.cancel(id));
      }
      return;
    }
    if (change.kind != WebworkNotificationChangeKind.raised) return;
    if (_shown.containsKey(entry.dedupeKey)) return;
    if (entry.kind == WebworkNotificationKind.reminderDue) {
      // Reminders raised at one check ring together: three or more as one
      // "N reminders due" notification (D8 §11.7).
      _batch.add(entry);
      if (_held == 0 && _batch.length == 1) {
        scheduleMicrotask(_flushReminders);
      }
      return;
    }
    _show(entry);
  }

  /// The reminders raised since the last flush.
  final List<WebworkNotification> _batch = [];

  int _held = 0;

  /// Holds the reminders raised until [releaseReminders], so a check that
  /// raises them across several awaits rings them together.
  void holdReminders() => _held++;

  /// Ends a [holdReminders]; the last one rings what was raised meanwhile.
  void releaseReminders() {
    if (_held == 0) return;
    if (--_held == 0) _flushReminders();
  }

  /// The platform id of the grouped reminders' notification.
  static const _groupKey = 'reminders:group';

  void _flushReminders() {
    final batch = List.of(_batch);
    _batch.clear();
    if (_disposed || batch.isEmpty) return;
    if (batch.length < 3) {
      batch.forEach(_show);
      return;
    }
    if (permission.value != WebworkSystemPermission.granted) return;
    final settings = app.notificationSettings.value;
    if (!(settings
            .sources[WebworkNotificationKind.reminderDue.source]
            ?.system ??
        true)) {
      return;
    }
    if (settings.quietHours?.covers(app.clock.now()) ?? false) return;
    final texts = _texts;
    final id = idOf(_groupKey);
    for (final entry in batch) {
      _shown[entry.dedupeKey] = id;
    }
    unawaited(
      notifier.show(
        WebworkSystemNotificationRequest(
          id: id,
          title: texts.text('notifications.systemTitleText.label'),
          body: texts.texts.count(
            'notifications.systemManyRemindersMessage',
            batch.length,
            params: {'count': batch.length},
          ),
          category: categories().firstWhere(
            (c) => c.id == WebworkSystemCategories.reminder,
          ),
          payload: _groupKey,
        ),
      ),
    );
  }

  void _show(WebworkNotification entry) {
    final request = _requestFor(entry);
    if (request == null) return;
    _shown[entry.dedupeKey] = request.id;
    unawaited(notifier.show(request));
  }

  /// What [entry] shows as, or null when it rings in the panel only: not a
  /// reminder or appointment, its source switched off for system
  /// notifications, within quiet hours, or no permission.
  WebworkSystemNotificationRequest? _requestFor(WebworkNotification entry) {
    if (permission.value != WebworkSystemPermission.granted) return null;
    final category = switch (entry.kind) {
      WebworkNotificationKind.reminderDue => WebworkSystemCategories.reminder,
      WebworkNotificationKind.appointmentStarting =>
        WebworkSystemCategories.appointment,
      _ => null,
    };
    if (category == null) return null;
    final settings = app.notificationSettings.value;
    if (!(settings.sources[entry.kind.source]?.system ?? true)) return null;
    if (settings.quietHours?.covers(app.clock.now()) ?? false) return null;
    final texts = _texts;
    final kindText = switch (entry.kind) {
      WebworkNotificationKind.reminderDue => texts.text(
        'notifications.systemReminderText.label',
      ),
      _ => texts.text('notifications.systemAppointmentText.label'),
    };
    return WebworkSystemNotificationRequest(
      id: idOf(entry.dedupeKey),
      title: texts.text('notifications.systemTitleText.label'),
      // An entry anchored in an encrypted document names only its kind: a
      // system notification is shown outside Webwork, on the lock screen
      // and in the platform's history.
      body: entry.memoryOnly ? kindText : entry.summary,
      category: categories().firstWhere((c) => c.id == category),
      payload: entry.dedupeKey,
    );
  }

  /// Carries out what the user chose for the entry [payload] names; a gone
  /// entry, an action the grade does not let run, or one that needs what is
  /// not there does nothing — the panel still lists the entry.
  void respond(String payload, String? actionId) {
    if (payload == _groupKey) {
      // The grouped reminders open the right panel's Notifications.
      app.revealActivity(notifications: true);
      return;
    }
    final entry = app.notifications.entryFor(payload);
    if (entry == null || !entry.isOpen) return;
    final texts = _texts;
    bool allowed(String element) => texts.auth(element).isInteractive;
    switch (actionId) {
      case null || 'open':
        if (!allowed('actions.openNotificationAction')) return;
        final anchor = entry.anchors.firstOrNull;
        if (anchor == null || !webworkOpenAnchorNow(app, anchor)) {
          app.revealActivity(notifications: true);
        }
      case 'complete':
        if (!allowed('actions.completeReminderAction')) return;
        final actions = app.reminderActions;
        if (actions == null) {
          app.revealActivity(notifications: true);
          return;
        }
        unawaited(actions.complete(entry));
      case 'dismiss':
        if (!allowed('actions.dismissNotificationAction')) return;
        app.notifications.dismiss(entry.dedupeKey);
      case final String id when id.startsWith('snooze:'):
        if (!allowed('actions.snoozeAction')) return;
        final index = int.tryParse(id.substring('snooze:'.length));
        if (index == null || index < 0 || index >= _steps.length) return;
        final step = _steps[index];
        final actions = app.reminderActions;
        if (entry.kind == WebworkNotificationKind.reminderDue &&
            actions != null) {
          unawaited(actions.snooze(entry, step));
        } else {
          app.notificationSources.snooze(entry, step);
        }
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_changes?.cancel());
    permission.dispose();
  }
}
