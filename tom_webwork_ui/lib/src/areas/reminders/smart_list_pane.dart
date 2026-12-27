/// The smart lists of the Reminders and Todos areas (D8 §11.3, D1 §7.11)
/// over the items an area gathers (`webworkGather`): the built-in lists of
/// `tom_todo_ui` and the user's smart-list sections of the open documents,
/// their filters evaluated by core's `webworkSmartListFiltersAdmit` — the
/// evaluation a smart list section prints with — and shown by
/// `tom_todo_ui`'s `TomSmartListView`, its rows `TomReminderRow`s.
///
/// Every write goes to the item's home store (`webworkWriteTodoItem`): a
/// checkbox completes the item with its repetition (`tomComplete`), the
/// reminder editor's answer replaces the fields it edits, *Move to Todos*
/// replaces the `reminder` type with `todo`. A user smart list's filters are
/// written into its section; a built-in list's are kept by the session.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_core_storage/settings.dart' show TomIdentity;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_query/tom_query.dart' show TomIndexEntry, TomPropertyQuery;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart' show tomShowNotice;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:uuid/uuid.dart';

import '../../content/attachment.dart' show webworkUiScope;
import '../../items/item_views.dart';
import '../../shell/app_state.dart';
import '../../texts/package_scope.dart';
import '../gathering.dart';
import '../todos/todos_area.dart'
    show webworkTodoItemWritable, webworkTodoTypeName, webworkWriteTodoItem;

/// What a smart-list pane shows: a built-in smart list, a smart-list
/// section of an open document, or a list's reminders (the Reminders
/// area's lists).
@immutable
class WebworkSmartListRef {
  const WebworkSmartListRef.builtIn(TomBuiltInSmartList this.builtIn)
    : locator = null,
      sectionId = null,
      isList = false;

  const WebworkSmartListRef.section(String this.locator, String this.sectionId)
    : builtIn = null,
      isList = false;

  /// The reminders at home in, or members of, the `list` section
  /// [sectionId].
  const WebworkSmartListRef.list(String this.locator, String this.sectionId)
    : builtIn = null,
      isList = true;

  final TomBuiltInSmartList? builtIn;
  final String? locator;
  final String? sectionId;
  final bool isList;

  /// Whether it is a smart list with filters (not a list).
  bool get filtered => !isList;

  /// A key naming it in the session (`builtin:today`,
  /// `smartlist:<locator>#<id>`, `list:<locator>#<id>`).
  String get key => builtIn != null
      ? 'builtin:${builtIn!.wire}'
      : '${isList ? 'list' : 'smartlist'}:$locator#$sectionId';

  @override
  bool operator ==(Object other) =>
      other is WebworkSmartListRef && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The smart-list sections of the open documents, in document order.
List<(String locator, WebworkSection section)> webworkUserSmartLists(
  WebworkAppState app,
) => [
  for (final MapEntry(key: locator, value: document)
      in app.workspace.documents.entries)
    for (final section in document.sections.values)
      if (section.type == WebworkBodyKind.smartlist) (locator, section),
];

/// The date-only time, `HH:MM`, of the `notifications` group.
String webworkDueTime(WebworkAppState app) {
  final minutes = app.notificationSettings.value.dateOnlyTime;
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';
}

/// The name of [ref]: a built-in list's, or its section's headline.
String webworkSmartListTitle(WebworkAppState app, WebworkSmartListRef ref) {
  if (ref.builtIn case final builtIn?) {
    return webworkInPackageScope(
      'tom_todo_ui',
      () => tomBuiltInSmartListTitle(builtIn),
    );
  }
  return app
          .workspace
          .documents[ref.locator]
          ?.sections[ref.sectionId]
          ?.headline ??
      ref.sectionId!;
}

/// The name of the list [item] is at home in: its section's headline, or
/// its todo file's name.
String webworkGatheredListLabel(WebworkAppState app, WebworkGatheredItem item) {
  if (item.todoFile case final file?) {
    return file.split(RegExp(r'[/\\]')).last;
  }
  final owner = item.entry.ownerId;
  return app.workspace.documents[item.locator]?.sections[owner]?.headline ??
      app.gathering.index.documents[item.locator]?.sections[owner] ??
      owner;
}

/// The smart lists' universe among [items]: everything that rings or is
/// due, every item typed `reminder`, and the done ones of these.
bool webworkInSmartLists(
  WebworkAppState app,
  WebworkGatheredItem item,
  List<String> types,
) {
  final payload = item.entry.payload;
  if (tomRingsOrIsDue(payload) || types.contains('reminder')) return true;
  return payload.status == TomTodoStatus.completed &&
      (payload.due != null || payload.reminders.isNotEmpty || payload.flag);
}

/// The items [ref] holds at [now] among what [areaId] gathers, filtered by
/// [filters] and, for a user smart list, by its condition and in its sort
/// order (D1 §7.11).
List<WebworkGatheredItem> webworkSmartListItemsOf(
  WebworkAppState app,
  String areaId,
  WebworkSmartListRef ref,
  TomSmartListFilters filters, {
  required DateTime now,
}) {
  final gathered = webworkGather(app, areaId).items;
  final filterMap = filters.toMap();
  bool admitted(WebworkGatheredItem item) => webworkSmartListFiltersAdmit(
    filterMap,
    item.entry,
    (key) => webworkGatheredValueOf(app, item, key),
  );
  if (ref.builtIn case final builtIn?) {
    final dueTime = webworkDueTime(app);
    return [
      for (final item in gathered)
        if (webworkInSmartLists(app, item, webworkGatheredTypes(app, item)) &&
            builtIn.contains(item.entry.payload, now, dueTime: dueTime) &&
            admitted(item))
          item,
    ];
  }
  final section = app.workspace.documents[ref.locator]?.sections[ref.sectionId];
  if (section == null) return const [];
  if (ref.isList) {
    final local = '#${ref.sectionId}';
    final full = '${ref.locator}#${ref.sectionId}';
    return [
      for (final item in gathered)
        if (item.locator == ref.locator &&
                item.entry.ownerId == ref.sectionId ||
            item.entry.payload.memberships.any(
              (m) => m.ref == local || m.ref == full,
            ))
          if (webworkGatheredTypes(app, item).contains('reminder')) item,
    ];
  }
  final TomPropertyQuery condition;
  try {
    condition = webworkSmartListCondition(section.content, today: now);
  } on FormatException {
    return const [];
  }
  final selected = <TomIndexEntry<TomItem>, WebworkGatheredItem>{
    for (final item in gathered)
      if (condition.matches((key) => webworkGatheredValueOf(app, item, key)) &&
          admitted(item))
        item.entry: item,
  };
  return [
    for (final entry in webworkSmartListSorted(
      selected.keys.toList(),
      section.content['sort'],
    ))
      selected[entry]!,
  ];
}

/// The chips "Add filter" offers over [items]: their types, lists, stores,
/// categories, tags, priorities, and the flag both ways.
List<TomSmartListChip> webworkSmartListFilterOptions(
  WebworkAppState app,
  List<WebworkGatheredItem> items,
) {
  final types = <String>{};
  final lists = <String>{};
  final stores = <String>{};
  final categories = <String>{};
  final tags = <String>{};
  final priorities = <String>{};
  for (final item in items) {
    final payload = item.entry.payload;
    types.addAll(webworkGatheredTypes(app, item));
    lists.add(
      item.todoFile != null ? item.entry.ownerId : '#${item.entry.ownerId}',
    );
    stores.add((item.entry.origin as WebworkIndexSource).name);
    categories.addAll(payload.categories);
    tags.addAll(payload.tags);
    if (payload.priority case final p?) priorities.add(p.wire);
  }
  List<TomSmartListChip> of(String key, Set<String> values) => [
    for (final v in values.toList()..sort()) TomSmartListChip(key, v),
  ];
  return [
    ...of('types', types),
    ...of('lists', lists),
    ...of('stores', stores),
    ...of('categories', categories),
    ...of('tags', tags),
    ...of('priorities', priorities),
    const TomSmartListChip('flagged', 'true'),
    const TomSmartListChip('flagged', 'false'),
  ];
}

/// Copies [edited]'s reminder fields — what the reminder editor edits —
/// onto [draft].
void webworkApplyReminderEdit(TomItem draft, TomItem edited) {
  draft
    ..headline = edited.headline
    ..description = edited.description
    ..due = edited.due
    ..reminders = edited.reminders
    ..repeat = edited.repeat
    ..remind = edited.remind
    ..nextRemind = edited.nextRemind
    ..priority = edited.priority
    ..flag = edited.flag
    ..container = edited.container?.copy()
    ..links = edited.links.copy();
}

/// A smart list of [areaId] in its middle panel.
class WebworkSmartListPane extends StatelessWidget {
  const WebworkSmartListPane({
    super.key,
    required this.app,
    required this.areaId,
    required this.smartList,
    this.query = '',
  });

  final WebworkAppState app;
  final String areaId;
  final WebworkSmartListRef smartList;

  /// The Search tab's words: only rows whose title or text holds them.
  final String query;

  static ValueKey<String> menuKey(String id) =>
      ValueKey('webwork-smart-list-menu-$id');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.reminders,
      app.gathering,
      app.workspace,
      app.notificationSettings,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final now = app.clock.now();
      final filters = app.reminders.filtersOf(app, smartList);
      final q = query.trim().toLowerCase();
      final items = [
        for (final item in webworkSmartListItemsOf(
          app,
          areaId,
          smartList,
          filters,
          now: now,
        ))
          if (q.isEmpty ||
              item.entry.payload.headline.toLowerCase().contains(q) ||
              (item.entry.payload.description?.toLowerCase().contains(q) ??
                  false))
            item,
      ];
      final byKey = <String, WebworkGatheredItem>{
        for (final item in items) _keyOf(item): item,
      };
      final options = webworkSmartListFilterOptions(
        app,
        webworkGather(app, areaId).items,
      );
      final listLabels = <String, String>{
        for (final item in webworkGather(app, areaId).items)
          item.todoFile != null ? item.entry.ownerId : '#${item.entry.ownerId}':
              webworkGatheredListLabel(app, item),
      };
      final section = smartList.locator == null
          ? null
          : app.workspace.documents[smartList.locator];
      final filtersWritable =
          smartList.filtered &&
          (smartList.builtIn != null ||
              (section != null && !app.isReadOnly(smartList.locator!)));
      final duplicateGrade = textScope.auth('reminders.duplicateButton');
      final view = webworkInPackageScope(
        'tom_todo_ui',
        () => TomSmartListView(
          key: ValueKey('webwork-smart-list-${smartList.key}'),
          title: webworkSmartListTitle(app, smartList),
          grouping: smartList.builtIn?.grouping ?? TomSmartListGrouping.none,
          now: now,
          dueTime: webworkDueTime(app),
          rows: [
            for (final MapEntry(:key, value: item) in byKey.entries)
              TomSmartListRow(
                key: key,
                item: item.entry.payload,
                listLabel: webworkGatheredListLabel(app, item),
                readOnly: !webworkTodoItemWritable(app, item),
              ),
          ],
          filters: filters,
          onFiltersChanged: filtersWritable
              ? (next) => app.reminders.setFilters(app, smartList, next)
              : null,
          filterOptions: smartList.filtered ? options : const [],
          chipLabel: (chip) => textScope.text(
            'reminders.chipText.label',
            params: {
              'filter': switch (chip.key) {
                'types' => textScope.text('reminders.typeFilterText.label'),
                'lists' => textScope.text('reminders.listFilterText.label'),
                'stores' => textScope.text('reminders.storeFilterText.label'),
                'categories' => textScope.text(
                  'reminders.categoryFilterText.label',
                ),
                'tags' => textScope.text('reminders.tagFilterText.label'),
                'priorities' => textScope.text(
                  'reminders.priorityFilterText.label',
                ),
                _ => textScope.text('reminders.flaggedFilterText.label'),
              },
              'value': switch (chip.key) {
                'types' => webworkTodoTypeName(chip.value),
                'lists' => listLabels[chip.value] ?? chip.value,
                _ => chip.value,
              },
            },
          ),
          onDuplicate: smartList.filtered && duplicateGrade.isInteractive
              ? () => unawaited(_duplicate(context, filters))
              : null,
          onToggle: (row) => unawaited(_toggle(context, byKey[row.key]!)),
          onOpen: (row) => unawaited(_open(context, byKey[row.key]!)),
          trailing: (row) => _menu(context, byKey[row.key]!),
          readOnlyTooltip: textScope.text('todos.openToEditText.label'),
        ),
      );
      return view;
    },
  );

  static String _keyOf(WebworkGatheredItem item) => item.todoFile != null
      ? 'file:${item.todoFile}#${item.entry.id}'
      : 'doc:${item.locator}#${item.entry.id}';

  Future<void> _toggle(BuildContext context, WebworkGatheredItem item) async {
    final payload = item.entry.payload;
    if (!tomSmartListOpen(payload)) {
      await webworkWriteTodoItem(
        app,
        item,
        (draft) => draft.changeStatus(
          TomTodoStatus.notStarted,
          on: app.clock.now().toUtc(),
        ),
        label: const ForgeText.id('reminders.reopenText.label'),
      );
      return;
    }
    var completeSubtasks = false;
    final open = tomOpenSubtasks(payload).length;
    if (open > 0) {
      final answer = await webworkInPackageScope(
        'tom_todo_ui',
        () => showTomOpenSubtasksDialog(context, count: open),
      );
      if (answer == null) return;
      completeSubtasks = answer;
    }
    final now = app.clock.now();
    await webworkWriteTodoItem(
      app,
      item,
      (draft) => tomComplete(
        draft,
        now,
        by: TomIdentity.attributionOf(app.authorId),
        completeSubtasks: completeSubtasks,
      ),
      label: const ForgeText.id('reminders.completeText.label'),
    );
  }

  Future<void> _open(BuildContext context, WebworkGatheredItem item) async {
    final edited = await webworkInPackageScope(
      'tom_todo_ui',
      () => showTomReminderEditor(
        context,
        item: item.entry.payload,
        now: app.clock.now(),
        readOnly: !webworkTodoItemWritable(app, item),
        dueTime: webworkDueTime(app),
      ),
    );
    if (edited == null) return;
    await webworkWriteTodoItem(
      app,
      item,
      (draft) => webworkApplyReminderEdit(draft, edited),
      label: const ForgeText.id('reminders.editText.label'),
    );
  }

  /// Duplicates the smart list as a new smart-list section of the document
  /// the user works in (the active tab's, else the first writable one),
  /// with [filters]; one undo step there. Checked when it runs.
  Future<void> _duplicate(
    BuildContext context,
    TomSmartListFilters filters,
  ) async {
    final textScope = ForgeTextScope(webworkUiScope());
    if (!textScope.auth('reminders.duplicateButton').isInteractive) return;
    final locator = webworkSmartListTarget(app);
    final document = locator == null ? null : app.workspace.documents[locator];
    if (document == null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        tomShowNotice(
          messenger,
          kind: 'reminders',
          textKey: const Key('webwork-reminders-no-document'),
          message: textScope.text('reminders.noDocumentText.label'),
        );
      }
      return;
    }
    final Map<String, Object?> body;
    if (smartList.builtIn case final builtIn?) {
      body = builtIn.duplicate(filters);
    } else {
      final source = app
          .workspace
          .documents[smartList.locator]
          ?.sections[smartList.sectionId];
      body = {
        ...?source?.content,
        if (filters.isEmpty) 'filters': null else 'filters': filters.toMap(),
      }..removeWhere((_, v) => v == null);
    }
    final id = const Uuid().v4();
    document.createSection(
      id: id,
      type: WebworkBodyKind.smartlist,
      headline: textScope.text(
        'reminders.copyHeadlineText.label',
        params: {'title': webworkSmartListTitle(app, smartList)},
      ),
      content: body,
      parentId: document.rootId,
      label: const ForgeText.id('reminders.duplicateText.label'),
    );
    app.reminders.showSmartList(WebworkSmartListRef.section(locator!, id));
  }

  Widget? _menu(BuildContext context, WebworkGatheredItem item) {
    final textScope = ForgeTextScope(webworkUiScope());
    final grade = textScope.auth('reminders.rowMenuIconButton');
    if (!grade.isVisible) return null;
    final types = webworkGatheredTypes(app, item);
    final writable = webworkTodoItemWritable(app, item);
    TomAuthState graded(String element) => textScope.auth(element);
    final moveOffered =
        writable &&
        types.contains('reminder') &&
        item.todoFile == null &&
        graded('reminders.moveToTodosButton').isVisible;
    final allFieldsOffered =
        item.locator != null &&
        !item.fromDeviceIndex &&
        graded('reminders.allFieldsButton').isVisible;
    if (!moveOffered && !allFieldsOffered) return null;
    return ForgeGraded(
      grade: grade,
      child: PopupMenuButton<String>(
        key: menuKey(item.entry.id),
        tooltip: textScope.text('reminders.rowMenuIconButton.tooltip'),
        enabled: grade.isInteractive,
        icon: const Icon(Icons.more_vert, size: 18),
        onSelected: (choice) async {
          switch (choice) {
            case 'move':
              if (!textScope
                  .auth('reminders.moveToTodosButton')
                  .isInteractive) {
                return;
              }
              await webworkWriteTodoItem(
                app,
                item,
                (draft) => draft
                  ..removeType(TomItemType.reminder)
                  ..addType(TomItemType.todo),
                label: const ForgeText.id('reminders.moveToTodosText.label'),
              );
            case 'fields':
              if (!context.mounted) return;
              await webworkShowAllFields(
                context,
                app,
                WebworkItemRef(locator: item.locator!, itemId: item.entry.id),
              );
          }
        },
        itemBuilder: (_) => [
          if (moveOffered)
            PopupMenuItem(
              key: ValueKey('webwork-reminders-move-${item.entry.id}'),
              enabled: graded('reminders.moveToTodosButton').isInteractive,
              value: 'move',
              child: Text(textScope.text('reminders.moveToTodosButton.label')),
            ),
          if (allFieldsOffered)
            PopupMenuItem(
              key: ValueKey('webwork-reminders-fields-${item.entry.id}'),
              enabled: graded('reminders.allFieldsButton').isInteractive,
              value: 'fields',
              child: Text(textScope.text('reminders.allFieldsButton.label')),
            ),
        ],
      ),
    );
  }
}

/// The document a new smart list goes into: the active tab's when it is
/// writable, else the first open writable document; null when there is
/// none.
String? webworkSmartListTarget(WebworkAppState app) {
  final active = app.tabs.activeTab?.documentLocator;
  if (active != null &&
      app.workspace.documents.containsKey(active) &&
      !app.isReadOnly(active)) {
    return active;
  }
  for (final locator in app.workspace.documents.keys) {
    if (!app.isReadOnly(locator)) return locator;
  }
  return null;
}
