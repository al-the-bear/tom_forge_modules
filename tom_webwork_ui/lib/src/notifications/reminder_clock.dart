/// The reminder clock (D8 §11.2, D4 §2.10): `tom_todo_model`'s reminder
/// rules over the loaded stores — every item of the open documents,
/// whatever its types, and the todo files' items.
///
/// At each check ([check]: every minute and when the documents change) an
/// item that rings is recorded (`due_reminded`, `acknowledged`, the remind
/// schedule advanced: an item edit, which goes into the device-local copy
/// with the next autosave) and raised as one `reminderDue` entry, derived
/// from its item: it follows the item and is resolved when the item is done
/// or gone. A waiting repeated item whose `next_repeat` has come is released.
/// A date-only `due` rings at the `notifications` group's date-only time; a
/// list switched off there does not ring. The system notifications ring the
/// raised entries (`WebworkSystemNotifications`).
///
/// It is the session's [WebworkReminderActions]: Complete
/// (`tomComplete`, a repetition included; with [askSubtasks] bound, a parent
/// asks about its open subtasks) and Snooze (`tomSnooze`) write the item's
/// home store; a read-only home refuses both, its entry saying so.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tom_core_storage/settings.dart' show TomIdentity;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_query/tom_query.dart' show TomIndexEntry;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart'
    show showTomOpenSubtasksDialog, tomReminderReadOnlyReason;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../texts/package_scope.dart';
import 'notifications_panel.dart' show WebworkReminderActions;

/// One item the clock reads: where it lives and what it is now.
class WebworkRingSource {
  const WebworkRingSource({
    required this.key,
    required this.item,
    required this.listId,
    this.locator,
    this.todoFile,
    this.readOnly = false,
  });

  /// `doc:<locator>#<id>` or `file:<path>#<id>`.
  final String key;
  final TomItem item;

  /// The list it is in, as the `notifications` group's `lists` names it:
  /// its holding section, or the todo file.
  final String listId;
  final String? locator;
  final String? todoFile;
  final bool readOnly;
}

/// The data keys of a raised reminder entry.
abstract final class WebworkReminderData {
  static const source = 'source';
  static const due = 'due';
  static const remind = 'remind';
  static const entries = 'entries';
  static const readOnly = 'readOnly';
}

/// The reminder clock of a session.
class WebworkReminderClock implements WebworkReminderActions {
  WebworkReminderClock(this.app);

  final WebworkAppState app;

  /// Asks whether to complete a parent's [count] open subtasks too (D8
  /// §11.2): true, false (leave them), null (cancel). Bound by the shell
  /// over its context; unbound, they are left open.
  @visibleForTesting
  Future<bool?> Function(int count)? askSubtasks;

  /// The question asked where the shell raises its dialogs
  /// (`WebworkAppState.flowContext`), or null while no shell is shown.
  Future<bool?> Function(int count)? get _askInShell {
    final context = app.flowContext?.call();
    if (context == null) return null;
    return (count) => webworkInPackageScope(
      'tom_todo_ui',
      () => showTomOpenSubtasksDialog(context, count: count),
    );
  }

  Timer? _timer;
  bool _checking = false;
  final Set<String> _raised = {};

  /// Checks every minute and when the documents change.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(check());
    });
    app.workspace.addListener(_onWorkspace);
    unawaited(check());
  }

  void _onWorkspace() => unawaited(check());

  WebworkNotificationSettings get _settings => app.notificationSettings.value;

  /// The date-only time, `HH:MM`.
  String get dueTime {
    final minutes = _settings.dateOnlyTime;
    return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
  }

  /// Every item the loaded stores hold that may ring.
  List<WebworkRingSource> sources() {
    final out = <WebworkRingSource>[];
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries) {
      final readOnly = app.isReadOnly(locator);
      for (final id in document.itemIds) {
        final item = document.item(id);
        if (item == null) continue;
        out.add(
          WebworkRingSource(
            key: 'doc:$locator#$id',
            item: item,
            listId: document.holderOf(id)?.id ?? id,
            locator: locator,
            readOnly: readOnly,
          ),
        );
      }
    }
    for (final TomIndexEntry<TomItem> entry in app.gathering.storeEntries) {
      if (entry.origin != WebworkIndexSource.todoFile) continue;
      final file = entry.ownerId;
      out.add(
        WebworkRingSource(
          key: 'file:$file#${entry.id}',
          item: entry.payload,
          listId: file,
          todoFile: file,
          readOnly: app.todoFileStores.stores[file]?.readOnly ?? false,
        ),
      );
    }
    return out;
  }

  WebworkRingSource? _sourceOf(String key) {
    for (final source in sources()) {
      if (source.key == key) return source;
    }
    return null;
  }

  static String _dedupeKey(String source) => 'reminder:$source';

  /// Writes [change] to [source]'s item in its home store, one undo step
  /// labelled [label]; answers whether it was written.
  Future<bool> _edit(
    WebworkRingSource source,
    void Function(TomItem item) change,
    ForgeText label,
  ) async {
    if (source.readOnly) return false;
    final locator = source.locator;
    if (locator != null) {
      final document = app.workspace.documents[locator];
      if (document == null || app.isReadOnly(locator)) return false;
      document.updateItem(source.item.id, change, label: label);
      return true;
    }
    final edit = await app.gathering.applyToStoreItem(
      source.item.id,
      change,
      label: label,
    );
    return edit != null;
  }

  /// One pass at [now] (the session's clock by default): releases the
  /// waiting items whose repetition has come, records and raises what
  /// rings, resolves the entries of items no longer there or done.
  Future<void> check({DateTime? now}) async {
    if (_checking) return;
    _checking = true;
    final system = app.systemNotifications?..holdReminders();
    try {
      final at = now ?? app.clock.now();
      final seen = <String>{};
      for (final source in sources()) {
        seen.add(source.key);
        if (tomReturnWhenDue(source.item.copy(), at)) {
          await _edit(
            source,
            (item) => tomReturnWhenDue(item, at),
            const ForgeText.id('notifications.repeatReturnsText.label'),
          );
          continue;
        }
        if (_settings.lists[source.listId] == false) continue;
        final ring = tomRingAt(source.item, at, dueTime: dueTime);
        if (ring == null) {
          if (!tomRingsAtAll(source.item.status)) _resolve(source.key);
          continue;
        }
        if (!source.readOnly) {
          await _edit(
            source,
            (item) => tomRecordRing(item, ring, at),
            const ForgeText.id('notifications.reminderRangText.label'),
          );
        }
        _raise(source, ring, at);
      }
      for (final key in _raised.toList()) {
        if (!seen.contains(key)) _resolve(key);
      }
    } finally {
      _checking = false;
      system?.releaseReminders();
    }
  }

  void _raise(WebworkRingSource source, TomRing ring, DateTime at) {
    final textScope = ForgeTextScope(webworkUiScope());
    final headline = source.item.headline.trim().isEmpty
        ? source.item.id
        : source.item.headline;
    final reason = source.readOnly
        ? webworkInPackageScope('tom_todo_ui', tomReminderReadOnlyReason)
        : null;
    app.notifications.raise(
      WebworkNotification(
        kind: WebworkNotificationKind.reminderDue,
        summary: reason == null
            ? headline
            : textScope.text(
                'notifications.readOnlyReminderText.label',
                params: {'title': headline, 'reason': reason},
              ),
        raisedAt: at,
        dedupeKey: _dedupeKey(source.key),
        origin: WebworkNotificationOrigin.derived,
        anchors: [
          if (source.locator case final locator?)
            WebworkNotificationAnchor(
              documentLocator: locator,
              itemId: source.item.id,
            ),
        ],
        data: {
          WebworkReminderData.source: source.key,
          if (ring.due) WebworkReminderData.due: 'true',
          if (ring.remind) WebworkReminderData.remind: 'true',
          if (ring.entries.isNotEmpty)
            WebworkReminderData.entries: ring.entries.join(','),
          WebworkReminderData.readOnly: ?reason,
        },
      ),
    );
    _raised.add(source.key);
  }

  void _resolve(String sourceKey) {
    if (_raised.remove(sourceKey)) {
      app.notifications.resolve(_dedupeKey(sourceKey));
    }
  }

  static TomRing _ringOf(WebworkNotification entry, DateTime at) => TomRing(
    due: entry.data[WebworkReminderData.due] == 'true',
    remind: entry.data[WebworkReminderData.remind] == 'true',
    entries: [
      for (final part in (entry.data[WebworkReminderData.entries] ?? '').split(
        ',',
      ))
        ?int.tryParse(part),
    ],
    since: at,
  );

  /// **Complete**: the item's completion, a repetition included; a parent
  /// asks about its open subtasks when [askSubtasks] is bound. A read-only
  /// home refuses it.
  @override
  Future<void> complete(WebworkNotification entry) async {
    final key = entry.data[WebworkReminderData.source];
    final source = key == null ? null : _sourceOf(key);
    if (source == null) {
      app.notifications.resolve(entry.dedupeKey);
      return;
    }
    if (source.readOnly) return;
    var completeSubtasks = false;
    final open = tomOpenSubtasks(source.item).length;
    final ask = askSubtasks ?? _askInShell;
    if (open > 0 && ask != null) {
      final answer = await ask(open);
      if (answer == null) return;
      completeSubtasks = answer;
    }
    final at = app.clock.now();
    final by = app.authorId;
    final written = await _edit(
      source,
      (item) => tomComplete(
        item,
        at,
        by: TomIdentity.attributionOf(by),
        completeSubtasks: completeSubtasks,
      ),
      const ForgeText.id('notifications.completeReminderText.label'),
    );
    if (written) _resolve(source.key);
  }

  /// **Snooze** until [step] (the `notifications` group's steps, or a time):
  /// the entries that rang get `snoozed_until`, the schedule its
  /// `next_remind`, the due date a one-shot entry. A read-only home refuses
  /// it.
  @override
  Future<void> snooze(WebworkNotification entry, String step) async {
    final key = entry.data[WebworkReminderData.source];
    final source = key == null ? null : _sourceOf(key);
    if (source == null || source.readOnly) return;
    final at = app.clock.now();
    final until =
        tomSnoozeMoment(step, at, defaultTime: dueTime) ??
        switch (WebworkNotificationSettings.snoozeDelay(
          step,
          at,
          dateOnlyTime: _settings.dateOnlyTime,
        )) {
          final delay? => at.add(delay),
          null => null,
        };
    if (until == null) return;
    final ring = _ringOf(entry, at);
    final written = await _edit(
      source,
      (item) => tomSnooze(item, ring, until),
      const ForgeText.id('notifications.snoozeReminderText.label'),
    );
    if (written) _resolve(source.key);
  }

  /// The nearest moments the loaded stores will ring at, at most [limit] —
  /// what a platform that schedules a bounded number of local notifications
  /// (iOS: 64, `10_woneb4`) is given — each with its source key.
  @visibleForTesting
  List<(String, DateTime)> upcoming({DateTime? now, int limit = 64}) =>
      tomNearestRings(
        [
          for (final source in sources())
            if (_settings.lists[source.listId] != false)
              (source.key, source.item),
        ],
        now ?? app.clock.now(),
        limit: limit,
        dueTime: dueTime,
      );

  void dispose() {
    _timer?.cancel();
    _timer = null;
    app.workspace.removeListener(_onWorkspace);
  }
}
