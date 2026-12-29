/// The Todos area (D8 §11.6, D4 §2.1): the items the area gathers
/// (`webworkGather`, D4 §2.1's two modes) as todo lists.
///
/// - **Left tabs.** Lists (every `list` section and every `*.todo.yaml` file
///   holding items, and *All lists*), Types (the item types shown, or the
///   type as the tree's first level), Tags and categories, Search, Links.
/// - **Middle panel.** One list — its home items and its members, each
///   marked — the aggregate over every list, or the type tree; a row is
///   D8 §4's row over the item (`tom_todo_ui`'s `TomTodoRow`), its menu
///   the statuses, *Make todo*, *Move to Reminders*, *All fields* (the
///   generic item view) and *Open in its list*.
/// - **Reminders and journal entries** show in their own type group unless
///   the item has a category, which files it under its list.
/// - **Writes** go to the item's home store (D8 §3.3): a document item
///   through its document's item index — one undo step in the document — a
///   todo file's through the file's store, the open file tab's own when the
///   file is open (D36 §7.2), so the tab shows the edit at once. An item of
///   the device index is read-only: opening it loads its document.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomScope, TomTexts;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../contacts/contacts_state.dart' show webworkContactOffers;
import '../../content/attachment.dart' show webworkUiScope;
import '../../items/item_views.dart';
import '../../items/links_panel.dart';
import '../../shell/app_state.dart';
import '../../texts/package_scope.dart';
import '../gathering.dart';
import '../reminders/reminders_area.dart' show WebworkSmartListEntries;
import '../reminders/smart_list_pane.dart'
    show WebworkSmartListPane, WebworkSmartListRef;

/// The ids of the Todos area and its left tabs.
abstract final class WebworkTodosIds {
  static const area = 'todos';
  static const listsTab = 'todos-lists';
  static const typesTab = 'todos-types';
  static const tagsTab = 'todos-tags';
  static const searchTab = 'todos-search';
  static const linksTab = 'todos-links';
}

/// What the middle panel shows.
enum WebworkTodosView {
  /// Every list, each a group.
  aggregate,

  /// One list: its home items and its members.
  list,

  /// The type tree: the item type as the first level, the list below.
  typeTree,

  /// A smart list (D8 §11.3: the built-in ones and the user's appear in
  /// Todos as in Reminders).
  smartList,
}

/// One list of the Todos area: a `list` section of a document, or a todo
/// file.
@immutable
class WebworkTodosList {
  const WebworkTodosList({
    required this.key,
    required this.label,
    this.locator,
    this.sectionId,
    this.todoFile,
  });

  /// `<locator>#<section>` for a section, `file:<path>` for a todo file.
  final String key;
  final String label;
  final String? locator;
  final String? sectionId;
  final String? todoFile;

  @override
  bool operator ==(Object other) =>
      other is WebworkTodosList && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The Todos area's state: its view, its list, its filters, its selection.
class WebworkTodosState extends ChangeNotifier {
  WebworkTodosView _view = WebworkTodosView.aggregate;
  String? _listKey;
  final Set<String> _hiddenTypes = {};
  final Set<String> _tags = {};
  final Set<String> _categories = {};
  String _query = '';
  String? _selectedId;
  WebworkSmartListRef? _smartList;

  WebworkTodosView get view => _view;

  /// The smart list shown in the [WebworkTodosView.smartList] view.
  WebworkSmartListRef? get smartList => _smartList;

  void showSmartList(WebworkSmartListRef ref) => _set(() {
    _view = WebworkTodosView.smartList;
    _smartList = ref;
    _listKey = null;
  });
  String? get listKey => _listKey;
  Set<String> get hiddenTypes => Set.unmodifiable(_hiddenTypes);
  Set<String> get tags => Set.unmodifiable(_tags);
  Set<String> get categories => Set.unmodifiable(_categories);
  String get query => _query;

  /// The selected item's id.
  String? get selectedId => _selectedId;

  /// Whether a filter narrows the rows.
  bool get filtered =>
      _hiddenTypes.isNotEmpty ||
      _tags.isNotEmpty ||
      _categories.isNotEmpty ||
      _query.trim().isNotEmpty;

  void showAggregate() => _set(() {
    _view = WebworkTodosView.aggregate;
    _listKey = null;
  });

  void showList(String key) => _set(() {
    _view = WebworkTodosView.list;
    _listKey = key;
  });

  /// The type as the tree's first level, or back to the lists.
  void showTypeTree(bool on) => _set(() {
    _view = on ? WebworkTodosView.typeTree : WebworkTodosView.aggregate;
    if (on) _listKey = null;
  });

  void toggleType(String type) => _set(() {
    if (!_hiddenTypes.remove(type)) _hiddenTypes.add(type);
  });

  void toggleTag(String tag) => _set(() {
    if (!_tags.remove(tag)) _tags.add(tag);
  });

  void toggleCategory(String category) => _set(() {
    if (!_categories.remove(category)) _categories.add(category);
  });

  void setQuery(String query) => _set(() => _query = query);

  void clearFilters() => _set(() {
    _hiddenTypes.clear();
    _tags.clear();
    _categories.clear();
    _query = '';
  });

  void select(String? id) => _set(() => _selectedId = id);

  void _set(void Function() change) {
    change();
    notifyListeners();
  }
}

/// The list [item] is at home in.
String webworkTodoListKeyOf(WebworkGatheredItem item) {
  if (item.todoFile case final file?) return 'file:$file';
  return '${item.locator}#${item.entry.ownerId}';
}

/// The order an item's types are its first-level type in: todo first.
const _typeOrder = ['todo', 'reminder', 'journal-entry'];

/// The type an item is filed under in the type tree and the type groups.
String webworkTodoPrimaryType(List<String> types) {
  for (final type in _typeOrder) {
    if (types.contains(type)) return type;
  }
  return types.isEmpty ? '' : types.first;
}

/// Whether [item] is a member, not a home item, of the section list
/// [list].
bool webworkIsTodoListMember(WebworkGatheredItem item, WebworkTodosList list) {
  final section = list.sectionId;
  if (section == null) return false;
  return item.entry.payload.memberships.any(
    (m) => m.ref == '#$section' || m.ref == '${list.locator}#$section',
  );
}

/// What the Todos area gathers, with each item's types.
class WebworkTodosRows {
  WebworkTodosRows._(this.gathered, this.types, this.lists);

  final WebworkGathered gathered;
  final Map<WebworkGatheredItem, List<String>> types;
  final List<WebworkTodosList> lists;

  factory WebworkTodosRows.of(WebworkAppState app) {
    final gathered = webworkGather(app, WebworkTodosIds.area);
    final types = <WebworkGatheredItem, List<String>>{
      for (final item in gathered.items) item: webworkGatheredTypes(app, item),
    };
    final lists = <String, WebworkTodosList>{};
    for (final item in gathered.items) {
      final key = webworkTodoListKeyOf(item);
      lists.putIfAbsent(key, () => _listOf(app, item, key));
    }
    // A list section of an open document holding no items yet is a list too.
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries) {
      for (final section in document.sections.values) {
        if (section.type != WebworkBodyKind.list) continue;
        final key = '$locator#${section.id}';
        lists.putIfAbsent(
          key,
          () => WebworkTodosList(
            key: key,
            label: section.headline,
            locator: locator,
            sectionId: section.id,
          ),
        );
      }
    }
    final sorted = lists.values.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return WebworkTodosRows._(gathered, types, sorted);
  }

  static WebworkTodosList _listOf(
    WebworkAppState app,
    WebworkGatheredItem item,
    String key,
  ) {
    if (item.todoFile case final file?) {
      return WebworkTodosList(
        key: key,
        label: file.split(RegExp(r'[/\\]')).last,
        todoFile: file,
      );
    }
    final locator = item.locator!;
    final owner = item.entry.ownerId;
    final headline =
        app.workspace.documents[locator]?.sections[owner]?.headline ??
        app.gathering.index.documents[locator]?.sections[owner] ??
        owner;
    return WebworkTodosList(
      key: key,
      label: headline,
      locator: locator,
      sectionId: owner,
    );
  }

  /// The list [key], or null.
  WebworkTodosList? listOf(String? key) {
    for (final list in lists) {
      if (list.key == key) return list;
    }
    return null;
  }

  /// Every type the items carry, in the order the Types tab lists them.
  List<String> get allTypes {
    final seen = <String>{for (final t in types.values) ...t};
    return [
      for (final t in _typeOrder)
        if (seen.contains(t)) t,
      ...seen.where((t) => !_typeOrder.contains(t)).toList()..sort(),
    ];
  }

  /// Every tag and category of the items, sorted.
  (List<String>, List<String>) get tagsAndCategories {
    final tags = <String>{};
    final categories = <String>{};
    for (final item in gathered.items) {
      tags.addAll(item.entry.payload.tags);
      categories.addAll(item.entry.payload.categories);
    }
    return (tags.toList()..sort(), categories.toList()..sort());
  }

  /// The items [state]'s filters let through.
  List<WebworkGatheredItem> filtered(WebworkTodosState state) {
    final query = state.query.trim().toLowerCase();
    return [
      for (final item in gathered.items)
        if (_passes(item, state, query)) item,
    ];
  }

  bool _passes(WebworkGatheredItem item, WebworkTodosState state, String q) {
    final payload = item.entry.payload;
    final itemTypes = types[item] ?? const [];
    if (state.hiddenTypes.isNotEmpty &&
        itemTypes.isNotEmpty &&
        itemTypes.every(state.hiddenTypes.contains)) {
      return false;
    }
    if (state.tags.isNotEmpty && !payload.tags.any(state.tags.contains)) {
      return false;
    }
    if (state.categories.isNotEmpty &&
        !payload.categories.any(state.categories.contains)) {
      return false;
    }
    if (q.isNotEmpty &&
        !payload.headline.toLowerCase().contains(q) &&
        !(payload.description?.toLowerCase().contains(q) ?? false)) {
      return false;
    }
    return true;
  }

  /// The group [item] is in in the aggregate: its type group for a reminder
  /// or a journal entry without a category (and not a todo), else its list.
  String groupOf(WebworkGatheredItem item) {
    final itemTypes = types[item] ?? const [];
    final primary = webworkTodoPrimaryType(itemTypes);
    if ((primary == 'reminder' || primary == 'journal-entry') &&
        item.entry.payload.categories.isEmpty) {
      return 'type:$primary';
    }
    return webworkTodoListKeyOf(item);
  }
}

/// The name of item type [wire] in the Todos area.
String webworkTodoTypeName(String wire) {
  final textScope = ForgeTextScope(webworkUiScope());
  return switch (wire) {
    'todo' => textScope.text('todos.typeTodoText.label'),
    'reminder' => textScope.text('todos.typeReminderText.label'),
    'journal-entry' => textScope.text('todos.typeJournalEntryText.label'),
    'issue' => textScope.text('todos.typeIssueText.label'),
    'dependency-change' => textScope.text(
      'todos.typeDependencyChangeText.label',
    ),
    'mindmap-node' => textScope.text('todos.typeMindmapNodeText.label'),
    'email' => textScope.text('todos.typeEmailText.label'),
    _ => textScope.text('todos.typeOtherText.label'),
  };
}

/// Writes [mutate] to [item] in its home store as one step labelled
/// [label]: a document item through its document's item index (an anchored
/// todo's edit recorded in the document's history), a todo file's through
/// its store. Answers whether anything was written; a read-only home (the
/// device index, a read-only document) writes nothing.
Future<bool> webworkWriteTodoItem(
  WebworkAppState app,
  WebworkGatheredItem item,
  void Function(TomItem draft) mutate, {
  required ForgeText label,
}) async {
  if (item.fromDeviceIndex) return false;
  final locator = item.locator;
  if (locator == null) {
    final edit = await app.gathering.applyToStoreItem(
      item.entry.id,
      mutate,
      label: label,
    );
    return edit != null;
  }
  if (app.isReadOnly(locator)) return false;
  final index = app.itemIndexFor(locator);
  if (index == null) return false;
  final edit = await index.apply(item.entry.id, mutate, label: label);
  if (edit is WebworkCollaborationTodoEdit) {
    app.workspace.documents[locator]?.recorder?.recordAnnotation(
      edit.annotationEdit,
    );
  }
  return edit != null;
}

/// Whether [item] can be edited where it is listed.
bool webworkTodoItemWritable(WebworkAppState app, WebworkGatheredItem item) {
  if (item.fromDeviceIndex) return false;
  final locator = item.locator;
  return locator == null || !app.isReadOnly(locator);
}

/// The Todos area's view of an item for the area view contract: a todo is
/// at home here; opening one selects it in its list.
WebworkAreaItemView webworkTodosItemView(WebworkAppState app) =>
    WebworkAreaItemView(
      areaId: WebworkTodosIds.area,
      isHome: (ref) =>
          app.workspace.documents[ref.locator]
              ?.item(ref.itemId)
              ?.hasStoredType(TomItemType.todo) ??
          false,
      row: (context, ref) => ListTile(
        key: ValueKey('todos-item-row-$ref'),
        dense: true,
        title: Text(
          app.workspace.documents[ref.locator]?.item(ref.itemId)?.headline ??
              ref.itemId,
        ),
      ),
      open: (ref) {
        final document = app.workspace.documents[ref.locator];
        final holder = document?.holderOf(ref.itemId);
        if (holder != null) {
          app.todos.showList('${ref.locator}#${holder.id}');
        }
        app.todos.select(ref.itemId);
      },
    );

/// The Todos area: its left tabs and its middle panel.
TomAreaRegistration webworkTodosArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkTodosIds.area,
    title: () => textScope.text('areas.todosView.title'),
    icon: Icons.checklist,
    grade: () => textScope.auth('areas.todosView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkTodosIds.listsTab,
        title: () => textScope.text('areas.todos.listsTab.text'),
        icon: Icons.list_alt,
        grade: () => textScope.auth('areas.todos.listsTab'),
        builder: (_) => WebworkTodosListsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkTodosIds.typesTab,
        title: () => textScope.text('areas.todos.typesTab.text'),
        icon: Icons.category_outlined,
        grade: () => textScope.auth('areas.todos.typesTab'),
        builder: (_) => WebworkTodosTypesPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkTodosIds.tagsTab,
        title: () => textScope.text('areas.todos.tagsTab.text'),
        icon: Icons.sell_outlined,
        grade: () => textScope.auth('areas.todos.tagsTab'),
        builder: (_) => WebworkTodosTagsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkTodosIds.searchTab,
        title: () => textScope.text('areas.todos.searchTab.text'),
        icon: Icons.search,
        grade: () => textScope.auth('areas.todos.searchTab'),
        builder: (_) => WebworkTodosSearchPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkTodosIds.linksTab,
        title: () => textScope.text('areas.todos.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.todos.linksTab'),
        builder: (_) => WebworkLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(builder: (_) => WebworkTodosPanel(app: app)),
  );
}

/// The Lists tab: *All lists*, *By type* and every list.
class WebworkTodosListsPanel extends StatelessWidget {
  const WebworkTodosListsPanel({super.key, required this.app});

  final WebworkAppState app;

  static const allKey = Key('webwork-todos-all-lists');

  static ValueKey<String> listKey(String key) =>
      ValueKey('webwork-todos-list-$key');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.todos,
      app.gathering,
      app.workspace,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final rows = WebworkTodosRows.of(app);
      final state = app.todos;
      final allGrade = textScope.auth('todos.allListsButton');
      return ListView(
        children: [
          if (allGrade.isVisible)
            ForgeGraded(
              grade: allGrade,
              child: ListTile(
                key: allKey,
                dense: true,
                leading: const Icon(Icons.all_inbox_outlined),
                title: Text(textScope.text('todos.allListsButton.label')),
                selected: state.view == WebworkTodosView.aggregate,
                enabled: allGrade.isInteractive,
                onTap: state.showAggregate,
              ),
            ),
          if (rows.lists.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(textScope.text('todos.noListsText.label')),
            ),
          for (final list in rows.lists)
            ListTile(
              key: listKey(list.key),
              dense: true,
              leading: Icon(
                list.todoFile == null
                    ? Icons.checklist
                    : Icons.description_outlined,
              ),
              title: Text(list.label, overflow: TextOverflow.ellipsis),
              selected:
                  state.view == WebworkTodosView.list &&
                  state.listKey == list.key,
              onTap: () => state.showList(list.key),
            ),
          // D8 §11.3: the smart lists, as in Reminders.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Text(
              textScope.text('todos.smartListsHeadingText.label'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          WebworkSmartListEntries(
            app: app,
            areaId: WebworkTodosIds.area,
            selected: state.view == WebworkTodosView.smartList
                ? state.smartList
                : null,
            onSelect: state.showSmartList,
          ),
        ],
      );
    },
  );
}

/// The Types tab: which item types show, and the type as the first level.
class WebworkTodosTypesPanel extends StatelessWidget {
  const WebworkTodosTypesPanel({super.key, required this.app});

  final WebworkAppState app;

  @visibleForTesting
  static const typeFirstKey = Key('webwork-todos-type-first');

  static ValueKey<String> typeKey(String type) =>
      ValueKey('webwork-todos-type-$type');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.todos,
      app.gathering,
      app.workspace,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final rows = WebworkTodosRows.of(app);
      final state = app.todos;
      final grade = textScope.auth('todos.typeFirstSwitch');
      return ListView(
        children: [
          if (grade.isVisible)
            ForgeGraded(
              grade: grade,
              child: SwitchListTile(
                key: typeFirstKey,
                dense: true,
                title: Text(textScope.text('todos.typeFirstSwitch.label')),
                value: state.view == WebworkTodosView.typeTree,
                onChanged: grade.isInteractive ? state.showTypeTree : null,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              textScope.text('todos.typesText.label'),
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          for (final type in rows.allTypes)
            CheckboxListTile(
              key: typeKey(type),
              dense: true,
              title: Text(webworkTodoTypeName(type)),
              value: !state.hiddenTypes.contains(type),
              onChanged: (_) => state.toggleType(type),
            ),
        ],
      );
    },
  );
}

/// The Tags and categories tab: chips that narrow the rows.
class WebworkTodosTagsPanel extends StatelessWidget {
  const WebworkTodosTagsPanel({super.key, required this.app});

  final WebworkAppState app;

  @visibleForTesting
  static ValueKey<String> tagKey(String tag) =>
      ValueKey('webwork-todos-tag-$tag');
  @visibleForTesting
  static ValueKey<String> categoryKey(String category) =>
      ValueKey('webwork-todos-category-$category');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.todos,
      app.gathering,
      app.workspace,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final (tags, categories) = WebworkTodosRows.of(app).tagsAndCategories;
      final state = app.todos;
      if (tags.isEmpty && categories.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Text(textScope.text('todos.noTagsText.label')),
        );
      }
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.labelMedium),
      );
      return ListView(
        children: [
          if (tags.isNotEmpty) ...[
            heading(textScope.text('todos.tagsText.label')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final tag in tags)
                    FilterChip(
                      key: tagKey(tag),
                      label: Text(tag),
                      selected: state.tags.contains(tag),
                      onSelected: (_) => state.toggleTag(tag),
                    ),
                ],
              ),
            ),
          ],
          if (categories.isNotEmpty) ...[
            heading(textScope.text('todos.categoriesText.label')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final category in categories)
                    FilterChip(
                      key: categoryKey(category),
                      label: Text(category),
                      selected: state.categories.contains(category),
                      onSelected: (_) => state.toggleCategory(category),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// The Search tab: the rows whose title or text holds the words.
class WebworkTodosSearchPanel extends StatefulWidget {
  const WebworkTodosSearchPanel({super.key, required this.app});

  final WebworkAppState app;

  static const fieldKey = Key('webwork-todos-search');
  static const clearKey = Key('webwork-todos-clear-filters');

  @override
  State<WebworkTodosSearchPanel> createState() =>
      _WebworkTodosSearchPanelState();
}

class _WebworkTodosSearchPanelState extends State<WebworkTodosSearchPanel> {
  late final TextEditingController _field = TextEditingController(
    text: widget.app.todos.query,
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final state = widget.app.todos;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: WebworkTodosSearchPanel.fieldKey,
              enabled: textScope.auth('todos.searchField').isInteractive,
              controller: _field,
              decoration: InputDecoration(
                labelText: textScope.text('todos.searchField.label'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: state.setQuery,
            ),
            if (state.filtered &&
                textScope.auth('todos.clearFiltersButton').isVisible)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: WebworkTodosSearchPanel.clearKey,
                  onPressed: () {
                    _field.clear();
                    state.clearFilters();
                  },
                  child: Text(textScope.text('todos.clearFiltersButton.label')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The middle panel: one list, the aggregate or the type tree.
class WebworkTodosPanel extends StatelessWidget {
  const WebworkTodosPanel({super.key, required this.app});

  final WebworkAppState app;

  static const emptyKey = Key('webwork-todos-empty');

  static ValueKey<String> groupKey(String group) =>
      ValueKey('webwork-todos-group-$group');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      app.todos,
      app.gathering,
      app.workspace,
    ]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final state = app.todos;
      if (state.view == WebworkTodosView.smartList && state.smartList != null) {
        return WebworkSmartListPane(
          app: app,
          areaId: WebworkTodosIds.area,
          smartList: state.smartList!,
          query: state.query,
        );
      }
      final rows = WebworkTodosRows.of(app);
      final items = rows.filtered(state);
      final groups = <String, List<WebworkGatheredItem>>{};
      final titles = <String, String>{};
      WebworkTodosList? list;
      switch (state.view) {
        case WebworkTodosView.list:
          list = rows.listOf(state.listKey);
          if (list != null) {
            final key = list.key;
            groups[key] = [
              for (final item in items)
                if (webworkTodoListKeyOf(item) == key ||
                    webworkIsTodoListMember(item, list))
                  item,
            ];
            titles[key] = list.label;
          }
        case WebworkTodosView.aggregate:
          for (final item in items) {
            final group = rows.groupOf(item);
            groups.putIfAbsent(group, () => []).add(item);
            titles[group] = group.startsWith('type:')
                ? webworkTodoTypeName(group.substring(5))
                : rows.listOf(group)?.label ?? group;
          }
        case WebworkTodosView.typeTree:
          for (final item in items) {
            final type = webworkTodoPrimaryType(rows.types[item] ?? const []);
            final listKey = webworkTodoListKeyOf(item);
            final group = '$type/$listKey';
            groups.putIfAbsent(group, () => []).add(item);
            titles[group] =
                '${webworkTodoTypeName(type)} · '
                '${rows.listOf(listKey)?.label ?? listKey}';
          }
        case WebworkTodosView.smartList:
          // Without a smart list chosen, nothing is shown.
          break;
      }
      final ordered = groups.keys.toList()
        ..sort(
          (a, b) =>
              titles[a]!.toLowerCase().compareTo(titles[b]!.toLowerCase()),
        );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WebworkGatheringNotice(areaId: WebworkTodosIds.area),
          Expanded(
            child: groups.values.every((g) => g.isEmpty)
                ? Center(
                    key: emptyKey,
                    child: Text(textScope.text('todos.emptyText.label')),
                  )
                : ListView(
                    children: [
                      for (final group in ordered) ...[
                        Padding(
                          key: groupKey(group),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Text(
                            titles[group]!,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        for (final item in groups[group]!)
                          WebworkTodoItemRow(
                            // The list and the id: a copied todo keeps its
                            // id, so one id may be in two lists at once.
                            key: WebworkTodoItemRow.rowKey(
                              webworkTodoListKeyOf(item),
                              item.entry.id,
                            ),
                            app: app,
                            item: item,
                            types: rows.types[item] ?? const [],
                            member:
                                list != null &&
                                webworkTodoListKeyOf(item) != list.key,
                            homeLabel: list == null
                                ? null
                                : rows
                                      .listOf(webworkTodoListKeyOf(item))
                                      ?.label,
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      );
    },
  );
}

/// The menu choices of a Todos row.
sealed class _RowChoice {
  const _RowChoice();
}

class _SetStatus extends _RowChoice {
  const _SetStatus(this.status);
  final TomTodoStatus status;
}

class _MakeTodo extends _RowChoice {
  const _MakeTodo();
}

class _MoveToReminders extends _RowChoice {
  const _MoveToReminders();
}

class _AllFields extends _RowChoice {
  const _AllFields();
}

class _OpenInList extends _RowChoice {
  const _OpenInList();
}

/// One row of the Todos area: D8 §4's row over the item, its home or
/// member mark, and the area's menu.
class WebworkTodoItemRow extends StatefulWidget {
  const WebworkTodoItemRow({
    super.key,
    required this.app,
    required this.item,
    required this.types,
    this.member = false,
    this.homeLabel,
  });

  final WebworkAppState app;
  final WebworkGatheredItem item;
  final List<String> types;

  /// Listed as a member of the list shown, not at home in it.
  final bool member;

  /// The item's home list, named on a member's mark.
  final String? homeLabel;

  static ValueKey<String> rowKey(String listKey, String id) =>
      ValueKey('webwork-todos-row-$listKey-$id');

  static ValueKey<String> menuKey(String id) =>
      ValueKey('webwork-todos-menu-$id');
  static ValueKey<String> markKey(String id) =>
      ValueKey('webwork-todos-mark-$id');

  @override
  State<WebworkTodoItemRow> createState() => _WebworkTodoItemRowState();
}

class _WebworkTodoItemRowState extends State<WebworkTodoItemRow> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item.entry.payload.headline,
  );
  final FocusNode _focus = FocusNode();

  WebworkAppState get _app => widget.app;
  WebworkGatheredItem get _item => widget.item;

  @override
  void didUpdateWidget(WebworkTodoItemRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final headline = _item.entry.payload.headline;
    if (!_focus.hasFocus && _title.text != headline) _title.text = headline;
  }

  @override
  void dispose() {
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _write(
    void Function(TomItem draft) mutate,
    ForgeText label,
  ) async {
    final textScope = ForgeTextScope(webworkUiScope());
    if (!textScope.auth('todos.rowMenuIconButton').isInteractive) return;
    await webworkWriteTodoItem(_app, _item, mutate, label: label);
  }

  /// The element a menu choice is graded by.
  static String? _elementOf(_RowChoice choice) => switch (choice) {
    _SetStatus() => null,
    _MakeTodo() => 'todos.makeTodoButton',
    _MoveToReminders() => 'todos.moveToRemindersButton',
    _AllFields() => 'todos.allFieldsButton',
    _OpenInList() => 'todos.openInListButton',
  };

  Future<void> _choose(_RowChoice choice) async {
    // Checked again when it runs, as every action is.
    if (_elementOf(choice) case final element?
        when !ForgeTextScope(webworkUiScope()).auth(element).isInteractive) {
      return;
    }
    // The two that read the context come first, before any await.
    if (choice is _AllFields) return _allFields();
    if (choice is _OpenInList) return _openInList();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    switch (choice) {
      case _SetStatus(:final status):
        await _write(
          (draft) => draft.changeStatus(status, on: today),
          const ForgeText.id('todos.setStatusText.label'),
        );
      case _MakeTodo():
        await _write(
          (draft) => draft.addType(TomItemType.todo),
          const ForgeText.id('todos.makeTodoText.label'),
        );
      case _MoveToReminders():
        await _write((draft) {
          draft
            ..removeType(TomItemType.todo)
            ..addType(TomItemType.reminder);
        }, const ForgeText.id('todos.moveToRemindersText.label'));
      case _AllFields() || _OpenInList():
        break;
    }
  }

  Future<void> _allFields() async {
    final locator = _item.locator;
    if (locator != null && !_item.fromDeviceIndex) {
      await webworkShowAllFields(
        context,
        _app,
        WebworkItemRef(locator: locator, itemId: _item.entry.id),
      );
      return;
    }
    if (_item.fromDeviceIndex) {
      await webworkOpenGatheredItem(context, _app, _item);
      return;
    }
    // A todo file's item: the generic view over the file's store.
    final edited = await webworkInPackageScope(
      'tom_todo_ui',
      () => showTomGenericItemView(
        context,
        item: _item.entry.payload,
        home: TomItemHomeCapabilities(
          heldFields: TomFieldSet.all,
          kind: TomItemHomeKind.todoFile,
          readOnly: false,
        ),
        typeContext: const TomItemTypeContext(),
        // D41 §5: references relative to the todo file.
        peopleOffers: webworkContactOffers(
          _app,
          itemLocator: _item.todoFile ?? '',
        ),
      ),
    );
    if (edited == null) return;
    await webworkWriteTodoItem(
      _app,
      _item,
      (draft) => tomCopyTodoDetails(edited, draft),
      label: const ForgeText.id('todos.editTodoText.label'),
    );
  }

  void _openInList() {
    final locator = _item.locator;
    if (locator == null) return;
    if (_item.fromDeviceIndex) {
      unawaited(webworkOpenGatheredItem(context, _app, _item));
      return;
    }
    webworkShowInItsArea(
      _app,
      WebworkItemRef(locator: locator, itemId: _item.entry.id),
    );
    webworkOpenInDocuments(
      _app,
      WebworkItemRef(locator: locator, itemId: _item.entry.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final payload = _item.entry.payload;
    final writable = webworkTodoItemWritable(_app, _item);
    final menuGrade = textScope.auth('todos.rowMenuIconButton');
    final isFileItem = _item.todoFile != null;
    final row = webworkInPackageScope(
      'tom_todo_ui',
      () => TomTodoRow(
        item: payload,
        readOnly: !writable || !menuGrade.isInteractive,
        readOnlyTooltip: writable
            ? null
            : textScope.text('todos.openToEditText.label'),
        controller: _title,
        focusNode: _focus,
        selected: _app.todos.selectedId == payload.id,
        onSelectedChanged: (on) => _app.todos.select(on ? payload.id : null),
        onToggleDone: () => unawaited(
          _write(
            (draft) => draft.changeStatus(
              payload.isDone
                  ? TomTodoStatus.notStarted
                  : TomTodoStatus.completed,
              on: DateTime.now().toUtc(),
            ),
            const ForgeText.id('todos.setStatusText.label'),
          ),
        ),
        onCommitTitle: (text) => unawaited(
          _write(
            (draft) => draft.headline = text.trim(),
            const ForgeText.id('todos.editTodoText.label'),
          ),
        ),
        onDetails: () => unawaited(_allFields()),
      ),
    );
    return Row(
      children: [
        Expanded(child: row),
        Tooltip(
          message: widget.member
              ? textScope.text(
                  'todos.memberText.label',
                  params: {'home': widget.homeLabel ?? ''},
                )
              : textScope.text('todos.homeText.label'),
          child: Icon(
            widget.member ? Icons.link : Icons.home_outlined,
            key: WebworkTodoItemRow.markKey(payload.id),
            size: 16,
          ),
        ),
        if (menuGrade.isVisible)
          ForgeGraded(
            grade: menuGrade,
            child: PopupMenuButton<_RowChoice>(
              key: WebworkTodoItemRow.menuKey(payload.id),
              tooltip: textScope.text('todos.rowMenuIconButton.tooltip'),
              enabled: menuGrade.isInteractive,
              icon: const Icon(Icons.more_vert, size: 18),
              onSelected: (choice) => unawaited(_choose(choice)),
              itemBuilder: (context) {
                TomAuthState graded(String element) => textScope.auth(element);
                final texts = webworkInPackageScope(
                  'tom_todo_ui',
                  () => TomTexts(TomScope.current),
                );
                return [
                  if (writable)
                    for (final status in TomTodoStatus.values)
                      if (status != TomTodoStatus.group &&
                          status != payload.status)
                        PopupMenuItem(
                          key: ValueKey(
                            'webwork-todos-status-${payload.id}-${status.name}',
                          ),
                          value: _SetStatus(status),
                          child: Text(
                            webworkInPackageScope(
                              'tom_todo_ui',
                              () => tomTodoStatusText(texts, status),
                            ),
                          ),
                        ),
                  if (writable &&
                      !widget.types.contains('todo') &&
                      !isFileItem &&
                      graded('todos.makeTodoButton').isVisible)
                    PopupMenuItem(
                      key: ValueKey('webwork-todos-make-todo-${payload.id}'),
                      enabled: graded('todos.makeTodoButton').isInteractive,
                      value: const _MakeTodo(),
                      child: Text(textScope.text('todos.makeTodoButton.label')),
                    ),
                  // A todo file stores no item types: its items are todos.
                  if (writable &&
                      widget.types.contains('todo') &&
                      !isFileItem &&
                      graded('todos.moveToRemindersButton').isVisible)
                    PopupMenuItem(
                      key: ValueKey(
                        'webwork-todos-move-to-reminders-${payload.id}',
                      ),
                      enabled: graded('todos.moveToRemindersButton')
                          .isInteractive,
                      value: const _MoveToReminders(),
                      child: Text(
                        textScope.text('todos.moveToRemindersButton.label'),
                      ),
                    ),
                  if (graded('todos.allFieldsButton').isVisible)
                    PopupMenuItem(
                      key: ValueKey('webwork-todos-all-fields-${payload.id}'),
                      enabled: graded('todos.allFieldsButton').isInteractive,
                      value: const _AllFields(),
                      child: Text(
                        textScope.text('todos.allFieldsButton.label'),
                      ),
                    ),
                  if (_item.locator != null &&
                      graded('todos.openInListButton').isVisible)
                    PopupMenuItem(
                      key: ValueKey('webwork-todos-open-${payload.id}'),
                      enabled: graded('todos.openInListButton').isInteractive,
                      value: const _OpenInList(),
                      child: Text(
                        textScope.text('todos.openInListButton.label'),
                      ),
                    ),
                ];
              },
            ),
          ),
      ],
    );
  }
}
