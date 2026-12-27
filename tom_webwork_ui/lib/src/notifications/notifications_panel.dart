/// The right panel's Notifications section (D4 §2.10): one list, newest
/// first, grouped by day, with **Needs you** pinned at the top; filter chips
/// by source; Mark all read and Clear done; tiles with their severity, time,
/// anchors and actions. Confirmations are no entries: they stay snack bars.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../ai/ai_install_dialog.dart' show showWebworkAiInstallDialog;
import '../content/attachment.dart' show webworkUiScope;
import '../lifecycle/save_flow.dart' show runWebworkSaveDocument;
import '../lifecycle/open_flow.dart' show runWebworkOpen;
import 'system_notifications.dart' show WebworkSystemPermission;
import '../merge/merge_view.dart' show showWebworkMergeView;
import '../shell/app_state.dart';
import 'notification_sources.dart';

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// The filter chips of a wave-1b1 build: no AI and no Messages chip, since
/// nothing of either kind is raised before wave 1b2.
const webworkNotificationChipSources = [
  WebworkNotificationSource.reminders,
  WebworkNotificationSource.calendar,
  WebworkNotificationSource.team,
  WebworkNotificationSource.sync,
  WebworkNotificationSource.app,
];

/// What the list is filtered to: everything, Needs you, or one source.
sealed class WebworkNotificationFilter {
  const WebworkNotificationFilter();
}

class WebworkAllNotifications extends WebworkNotificationFilter {
  const WebworkAllNotifications();
}

class WebworkNeedsYouNotifications extends WebworkNotificationFilter {
  const WebworkNeedsYouNotifications();
}

class WebworkSourceNotifications extends WebworkNotificationFilter {
  const WebworkSourceNotifications(this.source);
  final WebworkNotificationSource source;
}

/// The Notifications section.
class WebworkNotificationsPanel extends StatefulWidget {
  const WebworkNotificationsPanel({super.key});

  /// Keys for hosts and tests.
  static Key tileKey(String dedupeKey) =>
      ValueKey('webwork-notification-$dedupeKey');
  static Key actionKey(String action, String dedupeKey) =>
      ValueKey('webwork-notification-$action-$dedupeKey');
  static Key chipKey(String chip) =>
      ValueKey('webwork-notifications-chip-$chip');
  static const markAllReadKey = Key('webwork-notifications-mark-all-read');
  static const clearDoneKey = Key('webwork-notifications-clear-done');

  /// The button asking for system notifications, shown while they can be
  /// asked for (a browser asks only from a click).
  static const allowSystemKey = Key('webwork-notifications-allow-system');
  static const emptyKey = Key('webwork-notifications-empty');
  static const needsYouKey = Key('webwork-notifications-needs-you');
  static Key groupKey(String day) =>
      ValueKey('webwork-notifications-group-$day');

  @override
  State<WebworkNotificationsPanel> createState() =>
      _WebworkNotificationsPanelState();
}

class _WebworkNotificationsPanelState extends State<WebworkNotificationsPanel> {
  WebworkNotificationFilter _filter = const WebworkAllNotifications();
  StreamSubscription<WebworkNotificationChange>? _changes;
  WebworkNotificationCenter? _center;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final center = WebworkAppState.of(context).notifications;
    if (identical(center, _center)) return;
    unawaited(_changes?.cancel());
    _center = center;
    _changes = center.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  bool _passes(WebworkNotification entry) => switch (_filter) {
    WebworkAllNotifications() => true,
    WebworkNeedsYouNotifications() => entry.needsYou,
    WebworkSourceNotifications(:final source) => entry.kind.source == source,
  };

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = _texts();
    final center = app.notifications;
    final entries = center.entries.where(_passes).toList();
    final needsYou = _filter is WebworkAllNotifications
        ? entries.where((e) => e.needsYou).toList()
        : const <WebworkNotification>[];
    final rest = [
      for (final e in entries)
        if (!needsYou.contains(e)) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          filter: _filter,
          onFilter: (filter) => setState(() => _filter = filter),
          center: center,
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  key: WebworkNotificationsPanel.emptyKey,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      textScope.text('notifications.caughtUpText.label'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
                  children: [
                    if (needsYou.isNotEmpty) ...[
                      _Header(
                        key: WebworkNotificationsPanel.needsYouKey,
                        text: textScope.text(
                          'notifications.needsYouText.label',
                        ),
                      ),
                      for (final entry in needsYou) _EntryTile(entry: entry),
                    ],
                    for (final (day, group) in _byDay(rest)) ...[
                      _Header(
                        key: WebworkNotificationsPanel.groupKey(day.toString()),
                        text: _dayLabel(context, day),
                      ),
                      ..._tiles(group),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  /// The entries of one day as tiles; many open reminders due together
  /// are one expandable tile (D4 §2.10).
  List<Widget> _tiles(List<WebworkNotification> day) {
    final reminders = [
      for (final e in day)
        if (e.kind == WebworkNotificationKind.reminderDue && e.isOpen) e,
    ];
    if (reminders.length < _groupReminders) {
      return [for (final e in day) _EntryTile(entry: e)];
    }
    return [
      _ReminderGroup(entries: reminders),
      for (final e in day)
        if (!reminders.contains(e)) _EntryTile(entry: e),
    ];
  }

  static const _groupReminders = 3;

  static List<(DateTime, List<WebworkNotification>)> _byDay(
    List<WebworkNotification> entries,
  ) {
    final groups = <DateTime, List<WebworkNotification>>{};
    for (final entry in entries) {
      final local = entry.raisedAt.toLocal();
      (groups[DateTime(local.year, local.month, local.day)] ??= []).add(entry);
    }
    return [for (final e in groups.entries) (e.key, e.value)];
  }

  String _dayLabel(BuildContext context, DateTime day) {
    final textScope = _texts();
    final now = WebworkAppState.of(context).clock.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return textScope.text('notifications.todayText.label');
    if (day == today.subtract(const Duration(days: 1))) {
      return textScope.text('notifications.yesterdayText.label');
    }
    return MaterialLocalizations.of(context).formatMediumDate(day);
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.filter,
    required this.onFilter,
    required this.center,
  });

  final WebworkNotificationFilter filter;
  final ValueChanged<WebworkNotificationFilter> onFilter;
  final WebworkNotificationCenter center;

  @override
  Widget build(BuildContext context) {
    final textScope = _texts();
    Widget chip(
      String id,
      String label,
      TomAuthState grade,
      WebworkNotificationFilter value,
    ) {
      final selected = switch ((filter, value)) {
        (
          WebworkSourceNotifications(source: final a),
          WebworkSourceNotifications(source: final b),
        ) =>
          a == b,
        _ => filter.runtimeType == value.runtimeType,
      };
      return Padding(
        padding: const EdgeInsets.only(right: 4),
        child: ForgeGraded(
          grade: grade,
          child: ChoiceChip(
            key: WebworkNotificationsPanel.chipKey(id),
            label: Text(label),
            selected: selected,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => onFilter(value),
          ),
        ),
      );
    }

    final app = WebworkAppState.of(context);
    final hasUnread = center.unreadCount > 0;
    final hasDone = center.entries.any(
      (e) => e.state == WebworkNotificationState.done,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip(
                  'all',
                  textScope.text('notifications.allChip.label'),
                  textScope.auth('notifications.allChip'),
                  const WebworkAllNotifications(),
                ),
                chip(
                  'needsYou',
                  textScope.text('notifications.needsYouChip.label'),
                  textScope.auth('notifications.needsYouChip'),
                  const WebworkNeedsYouNotifications(),
                ),
                for (final source in webworkNotificationChipSources)
                  chip(
                    source.name,
                    webworkNotificationSourceLabel(source),
                    _sourceGrade(source),
                    WebworkSourceNotifications(source),
                  ),
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              if (app.systemNotifications case final system?)
                ValueListenableBuilder(
                  valueListenable: system.permission,
                  builder: (context, permission, _) =>
                      permission != WebworkSystemPermission.prompt
                      ? const SizedBox.shrink()
                      : _Action(
                          keyValue: WebworkNotificationsPanel.allowSystemKey,
                          label: textScope.text(
                            'actions.allowSystemNotificationsAction.label',
                          ),
                          grade: textScope.auth(
                            'actions.allowSystemNotificationsAction',
                          ),
                          onPressed: () {
                            // Checked again when it runs, as every action.
                            if (!_texts()
                                .auth('actions.allowSystemNotificationsAction')
                                .isInteractive) {
                              return;
                            }
                            unawaited(system.requestPermission());
                          },
                        ),
                ),
              _Action(
                keyValue: WebworkNotificationsPanel.markAllReadKey,
                label: textScope.text('actions.markAllReadAction.label'),
                grade: textScope.auth('actions.markAllReadAction'),
                onPressed: hasUnread ? center.markAllRead : null,
              ),
              _Action(
                keyValue: WebworkNotificationsPanel.clearDoneKey,
                label: textScope.text('actions.clearDoneAction.label'),
                grade: textScope.auth('actions.clearDoneAction'),
                onPressed: hasDone ? center.clearDone : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The chip label of [source].
String webworkNotificationSourceLabel(WebworkNotificationSource source) {
  final textScope = _texts();
  return switch (source) {
    WebworkNotificationSource.reminders => textScope.text(
      'notifications.remindersChip.label',
    ),
    WebworkNotificationSource.calendar => textScope.text(
      'notifications.calendarChip.label',
    ),
    WebworkNotificationSource.team => textScope.text(
      'notifications.teamChip.label',
    ),
    WebworkNotificationSource.ai => textScope.text(
      'notifications.aiChip.label',
    ),
    WebworkNotificationSource.sync => textScope.text(
      'notifications.syncChip.label',
    ),
    WebworkNotificationSource.messages => textScope.text(
      'notifications.messagesChip.label',
    ),
    WebworkNotificationSource.app => textScope.text(
      'notifications.appChip.label',
    ),
  };
}

/// The grade of [source]'s chip.
TomAuthState _sourceGrade(WebworkNotificationSource source) {
  final textScope = _texts();
  return switch (source) {
    WebworkNotificationSource.reminders => textScope.auth(
      'notifications.remindersChip',
    ),
    WebworkNotificationSource.calendar => textScope.auth(
      'notifications.calendarChip',
    ),
    WebworkNotificationSource.team => textScope.auth('notifications.teamChip'),
    WebworkNotificationSource.ai => textScope.auth('notifications.aiChip'),
    WebworkNotificationSource.sync => textScope.auth('notifications.syncChip'),
    WebworkNotificationSource.messages => textScope.auth(
      'notifications.messagesChip',
    ),
    WebworkNotificationSource.app => textScope.auth('notifications.appChip'),
  };
}

class _Header extends StatelessWidget {
  const _Header({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium),
  );
}

/// Many reminders due at once: one tile with the count, expandable, each
/// entry with its own actions.
class _ReminderGroup extends StatelessWidget {
  const _ReminderGroup({required this.entries});

  final List<WebworkNotification> entries;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: const Key('webwork-notifications-reminder-group'),
    leading: const Icon(Icons.alarm),
    title: Text(
      _texts().texts.count(
        'notifications.remindersDueMessage',
        entries.length,
        params: {'count': entries.length},
      ),
    ),
    children: [for (final e in entries) _EntryTile(entry: e)],
  );
}

/// One action of a tile, as its kind offers it (D4 §2.10's table).
class WebworkNotificationAction {
  const WebworkNotificationAction({
    required this.id,
    required this.element,
    required this.label,
    this.run,
  });

  /// The key part ([WebworkNotificationsPanel.actionKey]).
  final String id;

  /// The authorization element (`actions.<x>Action`).
  final String element;
  final String label;

  /// Null: greyed out (what it needs is gone or not built yet).
  final void Function(BuildContext context)? run;
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final WebworkNotification entry;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textScope = _texts();
    final done = entry.state == WebworkNotificationState.done;
    final mark = switch (entry.severity) {
      WebworkNotificationSeverity.info => scheme.outlineVariant,
      WebworkNotificationSeverity.important => scheme.primary,
      WebworkNotificationSeverity.urgent => scheme.error,
    };
    final unread = entry.state == WebworkNotificationState.unread;
    final actions = webworkNotificationActions(app, entry);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(entry.raisedAt.toLocal()));
    return InkWell(
      key: WebworkNotificationsPanel.tileKey(entry.dedupeKey),
      onTap: () => app.notifications.markRead(entry.dedupeKey),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: mark, width: 3)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    entry.summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: unread ? FontWeight.w600 : null,
                      color: done ? scheme.onSurfaceVariant : null,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(time, style: theme.textTheme.labelSmall),
              ],
            ),
            if (entry.anchors.isNotEmpty)
              Wrap(
                spacing: 4,
                children: [
                  for (final anchor in entry.anchors)
                    _AnchorLink(entry: entry, anchor: anchor),
                ],
              ),
            if (!done)
              Wrap(
                spacing: 2,
                children: [
                  for (final action in actions)
                    _Action(
                      keyValue: WebworkNotificationsPanel.actionKey(
                        action.id,
                        entry.dedupeKey,
                      ),
                      label: action.label,
                      grade: textScope.auth(action.element),
                      onPressed: action.run == null
                          ? null
                          : () {
                              app.notifications.markRead(entry.dedupeKey);
                              action.run!(context);
                            },
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// An anchor as a link: the section's headline (a password section's too,
/// never its content; S9), or the document's name. Greyed out when it no
/// longer resolves.
class _AnchorLink extends StatelessWidget {
  const _AnchorLink({required this.entry, required this.anchor});

  final WebworkNotification entry;
  final WebworkNotificationAnchor anchor;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final open = webworkOpenAnchor(app, anchor);
    final document = app.workspace.documents[anchor.documentLocator];
    final section = anchor.itemId == null
        ? null
        : document?.sections[anchor.itemId];
    final label = section != null && section.headline.isNotEmpty
        ? section.headline
        : webworkPlaceName(anchor.documentLocator);
    return TextButton.icon(
      key: ValueKey(
        'webwork-notification-anchor-${entry.dedupeKey}-${anchor.itemId}',
      ),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      icon: const Icon(Icons.link, size: 14),
      label: Text(label, overflow: TextOverflow.ellipsis),
      onPressed: open == null ? null : () => open(context),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.keyValue,
    required this.label,
    required this.grade,
    required this.onPressed,
  });

  final Key keyValue;
  final String label;
  final TomAuthState grade;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ForgeGraded(
    grade: grade,
    child: TextButton(
      key: keyValue,
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}

/// Opens what [anchor] names — the section's tab, the document's root —
/// or null when it does not resolve (its document is not open, the section
/// is gone).
void Function(BuildContext context)? webworkOpenAnchor(
  WebworkAppState app,
  WebworkNotificationAnchor anchor, {
  bool inAnnotations = false,
}) {
  if (_anchorSection(app, anchor) == null) return null;
  return (_) => webworkOpenAnchorNow(app, anchor, inAnnotations: inAnnotations);
}

/// Opens [anchor]'s section now, as [webworkOpenAnchor]'s action does;
/// false when its document is not open or the section is gone. For callers
/// without a `BuildContext`: a system notification's Open.
bool webworkOpenAnchorNow(
  WebworkAppState app,
  WebworkNotificationAnchor anchor, {
  bool inAnnotations = false,
}) {
  final sectionId = _anchorSection(app, anchor);
  if (sectionId == null) return false;
  app.tabs.openSection(locator: anchor.documentLocator, sectionId: sectionId);
  if (inAnnotations) app.revealActivity(annotations: true);
  return true;
}

String? _anchorSection(WebworkAppState app, WebworkNotificationAnchor anchor) {
  final document = app.workspace.documents[anchor.documentLocator];
  if (document == null) return null;
  final sectionId = anchor.itemId ?? document.rootId;
  return document.sections.containsKey(sectionId) ? sectionId : null;
}

/// The actions of [entry]'s tile, by its kind (D4 §2.10's table): a
/// `switch` over every kind, so a new kind is a compile error here until
/// its tile is written.
List<WebworkNotificationAction> webworkNotificationActions(
  WebworkAppState app,
  WebworkNotification entry,
) {
  final textScope = _texts();
  final first = entry.anchors.firstOrNull;
  final key = entry.dedupeKey;
  final locator = first?.documentLocator;
  WebworkNotificationAction open({bool inAnnotations = false}) =>
      WebworkNotificationAction(
        id: 'open',
        element: 'actions.openNotificationAction',
        label: textScope.text('actions.openNotificationAction.label'),
        run: first == null
            ? null
            : webworkOpenAnchor(app, first, inAnnotations: inAnnotations),
      );
  final dismiss = WebworkNotificationAction(
    id: 'dismiss',
    element: 'actions.dismissNotificationAction',
    label: textScope.text('actions.dismissNotificationAction.label'),
    run: (_) => app.notifications.dismiss(key),
  );
  final snooze = WebworkNotificationAction(
    id: 'snooze',
    element: 'actions.snoozeAction',
    label: textScope.text('actions.snoozeAction.label'),
    run: (context) => _snooze(context, app, entry),
  );
  WebworkNotificationAction details() => WebworkNotificationAction(
    id: 'details',
    element: 'actions.detailsAction',
    label: textScope.text('actions.detailsAction.label'),
    run: (context) => _details(context, entry),
  );
  // A reminder of an item whose home is read-only (a locked KDBX, a
  // read-only document) is not completed or snoozed: its entry says why, and
  // only Open is offered (D8 §11.7).
  final refused = entry.data['readOnly'] != null;
  return switch (entry.kind) {
    WebworkNotificationKind.reminderDue => [
      WebworkNotificationAction(
        id: 'complete',
        element: 'actions.completeReminderAction',
        label: textScope.text('actions.completeReminderAction.label'),
        run: app.reminderActions == null || refused
            ? null
            : (_) => unawaited(app.reminderActions!.complete(entry)),
      ),
      refused
          ? WebworkNotificationAction(
              id: snooze.id,
              element: snooze.element,
              label: snooze.label,
            )
          : snooze,
      open(),
    ],
    WebworkNotificationKind.appointmentStarting => [open(), snooze, dismiss],
    WebworkNotificationKind.teamAnnotation => [
      open(inAnnotations: true),
      WebworkNotificationAction(
        id: 'reply',
        element: 'actions.replyAction',
        label: textScope.text('actions.replyAction.label'),
        run: first == null
            ? null
            : webworkOpenAnchor(app, first, inAnnotations: true),
      ),
      dismiss,
    ],
    WebworkNotificationKind.reviewCopyReturned => [open(), dismiss],
    WebworkNotificationKind.scriptRunFailed => [
      open(),
      WebworkNotificationAction(
        id: 'output',
        element: 'actions.showOutputAction',
        label: textScope.text('actions.showOutputAction.label'),
        run: _showOutput(app, first),
      ),
      dismiss,
    ],
    WebworkNotificationKind.syncConflict => [
      WebworkNotificationAction(
        id: 'review',
        element: 'actions.reviewConflictAction',
        label: textScope.text('actions.reviewConflictAction.label'),
        run: locator == null || !app.workspace.documents.containsKey(locator)
            ? null
            : (context) =>
                  unawaited(showWebworkMergeView(context, locator: locator)),
      ),
      open(),
    ],
    WebworkNotificationKind.setupNeeded => [
      ?_setupAction(app, entry),
      WebworkNotificationAction(
        id: 'settings',
        element: 'actions.openSettingsAction',
        label: textScope.text('actions.openSettingsAction.label'),
        run: (_) => app.showConfiguration(),
      ),
    ],
    WebworkNotificationKind.syncRefused => [
      WebworkNotificationAction(
        id: 'retry',
        element: 'actions.retryAction',
        label: textScope.text('actions.retryAction.label'),
        run: locator == null
            ? null
            : (_) => unawaited(app.sync.syncNow(locator: locator)),
      ),
      details(),
    ],
    WebworkNotificationKind.annotationsUndelivered => [
      WebworkNotificationAction(
        id: 'retry',
        element: 'actions.retryAction',
        label: textScope.text('actions.retryAction.label'),
        run: app.annotations == null
            ? null
            : (_) => unawaited(app.annotations!.retryUndelivered()),
      ),
      details(),
    ],
    WebworkNotificationKind.annotationAnchorLost => [
      open(inAnnotations: true),
      dismiss,
    ],
    // Wave 1b2 (messages, AI) and wave 3 (D18 §4.2): raised by nothing yet.
    WebworkNotificationKind.messageReceived ||
    WebworkNotificationKind.aiItemsChanged ||
    WebworkNotificationKind.aiDecisionPending ||
    WebworkNotificationKind.aiPromptFailed ||
    WebworkNotificationKind.replanOccurred ||
    WebworkNotificationKind.eventConflictDetected ||
    WebworkNotificationKind.milestoneShifted ||
    WebworkNotificationKind.mailTriageAlert => [open(), dismiss],
  };
}

/// Opens the script section [anchor] names with its result unfolded, or
/// null when it no longer resolves.
void Function(BuildContext context)? _showOutput(
  WebworkAppState app,
  WebworkNotificationAnchor? anchor,
) {
  final sectionId = anchor?.itemId;
  if (anchor == null || sectionId == null) return null;
  final opener = webworkOpenAnchor(app, anchor);
  if (opener == null) return null;
  return (context) {
    opener(context);
    app.scripts.setExpanded(anchor.documentLocator, sectionId, true);
  };
}

WebworkNotificationAction? _setupAction(
  WebworkAppState app,
  WebworkNotification entry,
) {
  final textScope = _texts();
  final locator = entry.anchors.firstOrNull?.documentLocator;
  return switch (entry.data['setup']) {
    WebworkSetupKinds.key when locator != null => WebworkNotificationAction(
      id: 'enterKey',
      element: 'actions.enterKeyAction',
      label: textScope.text('actions.enterKeyAction.label'),
      run: (context) => unawaited(
        runWebworkOpen(
          context,
          pickLocator: (_) async => locator,
          reveal: false,
        ),
      ),
    ),
    WebworkSetupKinds.ai => WebworkNotificationAction(
      id: 'install',
      element: 'actions.installAiAction',
      label: textScope.text('actions.installAiAction.label'),
      run: app.ai.serverInstall == null
          ? null
          : (context) => unawaited(showWebworkAiInstallDialog(context, app.ai)),
    ),
    WebworkSetupKinds.localCopy when locator != null =>
      WebworkNotificationAction(
        id: 'save',
        element: 'actions.saveNowAction',
        label: textScope.text('actions.saveNowAction.label'),
        run: app.workspace.documents.containsKey(locator)
            ? (context) => unawaited(runWebworkSaveDocument(context, locator))
            : null,
      ),
    _ => null,
  };
}

Future<void> _snooze(
  BuildContext context,
  WebworkAppState app,
  WebworkNotification entry,
) async {
  final steps = app.notificationSettings.value.snoozeSteps;
  final textScope = _texts();
  // Below the button, as a popup menu button places its menu.
  final box = context.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final position = box == null || overlay == null
      ? RelativeRect.fill
      : RelativeRect.fromRect(
          Rect.fromPoints(
            box.localToGlobal(Offset.zero, ancestor: overlay),
            box.localToGlobal(
              box.size.bottomRight(Offset.zero),
              ancestor: overlay,
            ),
          ),
          Offset.zero & overlay.size,
        );
  final step = await showMenu<String>(
    context: context,
    position: position,
    items: [
      for (final step in steps)
        PopupMenuItem(
          key: ValueKey('webwork-notification-snooze-$step'),
          value: step,
          child: Text(
            step == 'tomorrow'
                ? textScope.text('notifications.snoozeTomorrowText.label')
                : textScope.text(
                    'notifications.snoozeForText.label',
                    params: {'step': step},
                  ),
          ),
        ),
    ],
  );
  if (step == null) return;
  if (entry.kind == WebworkNotificationKind.reminderDue &&
      app.reminderActions != null) {
    unawaited(app.reminderActions!.snooze(entry, step));
    return;
  }
  app.notificationSources.snooze(entry, step);
}

Future<void> _details(BuildContext context, WebworkNotification entry) {
  final textScope = _texts();
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-notification-details'),
      title: Text(textScope.text('notifications.detailsDialog.title')),
      content: Text(entry.summary),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(textScope.text('notifications.closeButton.label')),
        ),
      ],
    ),
  );
}

/// What the reminder clock (`07_woneb6`) does from a reminder's tile and its
/// system notification: Complete and Snooze write through the item model.
/// Null until it is bound: Complete is then greyed out and Snooze only
/// snoozes the entry. No `BuildContext`: a system notification's action
/// arrives with none.
abstract interface class WebworkReminderActions {
  Future<void> complete(WebworkNotification entry);
  Future<void> snooze(WebworkNotification entry, String step);
}
