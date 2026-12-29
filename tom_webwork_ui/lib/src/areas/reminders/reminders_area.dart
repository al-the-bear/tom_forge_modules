/// The Reminders area (D8 §11.1–§11.3, D4 §2.1), with Apple's Reminders as
/// the reference, over what the area gathers (`webworkGather`):
///
/// - **Left tabs.** Lists: the smart lists — Today, Scheduled, Flagged, All,
///   Completed and the user's smart-list sections — each with its count,
///   then the lists holding reminders (a `list` section with a reminder at
///   home in it: its name, its colour and its icon, in document order);
///   Search; Links.
/// - **Middle panel.** The chosen smart list or list (`WebworkSmartListPane`,
///   `tom_todo_ui`'s smart-list view): its rows, its filters as chips,
///   "Duplicate as new smart list"; a row's checkbox completes it (its
///   repetition applied), a tap opens the reminder editor, its menu has
///   *Move to Todos* and *All fields*.
/// - **The area's badge** counts the open items in Today.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../content/attachment.dart' show webworkUiScope;
import '../../items/links_panel.dart';
import '../../shell/app_state.dart';
import '../gathering.dart';
import 'smart_list_pane.dart';

/// The ids of the Reminders area and its left tabs.
abstract final class WebworkRemindersIds {
  static const area = 'reminders';
  static const listsTab = 'reminders-lists';
  static const searchTab = 'reminders-search';
  static const linksTab = 'reminders-links';
}

/// The Reminders area's choice (a smart list or a list), the Search tab's
/// words and the built-in smart lists' filters — kept by the session, also
/// for the Todos area's smart lists (a user smart list keeps its filters in
/// its section).
class WebworkRemindersState extends ChangeNotifier {
  WebworkSmartListRef? _smartList = const WebworkSmartListRef.builtIn(
    TomBuiltInSmartList.today,
  );
  String? _listKey;
  String _query = '';
  final Map<TomBuiltInSmartList, TomSmartListFilters> _builtInFilters = {};

  /// The smart list shown, or null while a list is.
  WebworkSmartListRef? get smartList => _smartList;

  /// The list shown (`<locator>#<section id>`), or null while a smart list
  /// is.
  String? get listKey => _listKey;
  String get query => _query;

  void showSmartList(WebworkSmartListRef ref) {
    _smartList = ref;
    _listKey = null;
    notifyListeners();
  }

  void showList(String key) {
    _listKey = key;
    _smartList = null;
    notifyListeners();
  }

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  /// [ref]'s filters: a built-in list's as the session keeps them, a user
  /// smart list's from its section.
  TomSmartListFilters filtersOf(WebworkAppState app, WebworkSmartListRef ref) {
    if (ref.builtIn case final builtIn?) {
      return _builtInFilters[builtIn] ?? const TomSmartListFilters();
    }
    if (!ref.filtered) return const TomSmartListFilters();
    final section =
        app.workspace.documents[ref.locator]?.sections[ref.sectionId];
    final raw = section?.content['filters'];
    try {
      return TomSmartListFilters.fromMap(raw is Map ? raw : null);
    } on FormatException {
      return const TomSmartListFilters();
    }
  }

  /// Keeps [filters] with [ref]: a user smart list's written into its
  /// section (one undo step), a built-in's kept by the session.
  void setFilters(
    WebworkAppState app,
    WebworkSmartListRef ref,
    TomSmartListFilters filters,
  ) {
    if (ref.builtIn case final builtIn?) {
      _builtInFilters[builtIn] = filters;
      notifyListeners();
      return;
    }
    if (!ref.filtered) return;
    final locator = ref.locator!;
    final document = app.workspace.documents[locator];
    final section = document?.sections[ref.sectionId];
    if (document == null || section == null || app.isReadOnly(locator)) {
      return;
    }
    final body = {...section.content}..remove('filters');
    if (!filters.isEmpty) body['filters'] = filters.toMap();
    document.updateContent(
      section.id,
      body,
      label: const ForgeText.id('reminders.filtersText.label'),
    );
    notifyListeners();
  }
}

/// One list holding reminders: a `list` section of an open document.
@immutable
class WebworkReminderList {
  const WebworkReminderList({required this.locator, required this.section});

  final String locator;
  final WebworkSection section;

  String get key => '$locator#${section.id}';
}

/// The lists holding reminders, in document order: every `list` section
/// of an open document with an item typed `reminder` at home in it.
List<WebworkReminderList> webworkReminderLists(WebworkAppState app) {
  final holding = <String>{};
  for (final item in webworkGather(app, WebworkRemindersIds.area).items) {
    if (item.locator == null || item.fromDeviceIndex) continue;
    if (webworkGatheredTypes(app, item).contains('reminder')) {
      holding.add('${item.locator}#${item.entry.ownerId}');
    }
  }
  return [
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries)
      for (final section in document.sections.values)
        if (section.type == WebworkBodyKind.list &&
            holding.contains('$locator#${section.id}'))
          WebworkReminderList(locator: locator, section: section),
  ];
}

/// The colour a list's `presentation.colour` names, or null.
Color? webworkListColour(WebworkSection section) {
  final hex = section.presentationView?.colour;
  if (hex == null || hex.length != 7 || !hex.startsWith('#')) return null;
  final value = int.tryParse(hex.substring(1), radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// The icon a list's `presentation.icon` names (the shell's icon set);
/// the list icon for a name it does not know.
IconData webworkListIcon(WebworkSection section) =>
    switch (section.presentationView?.icon) {
      'star' => Icons.star_outline,
      'home' => Icons.home_outlined,
      'work' => Icons.work_outline,
      'cart' || 'shopping' => Icons.shopping_cart_outlined,
      'flag' => Icons.flag_outlined,
      'heart' => Icons.favorite_outline,
      'book' => Icons.menu_book_outlined,
      'calendar' => Icons.calendar_today_outlined,
      _ => Icons.list,
    };

/// How many open items Today holds now: the area's badge.
int webworkDueReminderCount(WebworkAppState app) => webworkSmartListItemsOf(
  app,
  WebworkRemindersIds.area,
  const WebworkSmartListRef.builtIn(TomBuiltInSmartList.today),
  const TomSmartListFilters(),
  now: app.clock.now(),
).length;

/// The area's badge: [webworkDueReminderCount], counted again when the
/// documents, the gathering or the settings change.
class WebworkDueRemindersBadge extends ValueNotifier<int> {
  WebworkDueRemindersBadge(this.app) : super(0) {
    _listenable.addListener(_count);
    _count();
  }

  final WebworkAppState app;
  late final Listenable _listenable = Listenable.merge([
    app.workspace,
    app.gathering,
    app.notificationSettings,
  ]);

  void _count() => value = webworkDueReminderCount(app);

  @override
  void dispose() {
    _listenable.removeListener(_count);
    super.dispose();
  }
}

/// The Reminders area: its left tabs, its middle panel and its badge.
TomAreaRegistration webworkRemindersArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkRemindersIds.area,
    title: () => textScope.text('areas.remindersView.title'),
    icon: Icons.notifications_active_outlined,
    grade: () => textScope.auth('areas.remindersView'),
    badge: app.dueRemindersBadge,
    leftTabs: [
      TomAreaTab(
        id: WebworkRemindersIds.listsTab,
        title: () => textScope.text('areas.reminders.listsTab.text'),
        icon: Icons.checklist_rtl,
        grade: () => textScope.auth('areas.reminders.listsTab'),
        builder: (_) => WebworkRemindersListsPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkRemindersIds.searchTab,
        title: () => textScope.text('areas.reminders.searchTab.text'),
        icon: Icons.search,
        grade: () => textScope.auth('areas.reminders.searchTab'),
        builder: (_) => WebworkRemindersSearchPanel(app: app),
      ),
      TomAreaTab(
        id: WebworkRemindersIds.linksTab,
        title: () => textScope.text('areas.reminders.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.reminders.linksTab'),
        builder: (_) => WebworkLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(
      builder: (_) => WebworkRemindersPanel(app: app),
    ),
  );
}

/// The smart lists' entries of a left panel: the built-in lists and the
/// user's smart-list sections, each with its count. [selected] marks one,
/// [onSelect] chooses one.
class WebworkSmartListEntries extends StatelessWidget {
  const WebworkSmartListEntries({
    super.key,
    required this.app,
    required this.areaId,
    required this.selected,
    required this.onSelect,
  });

  final WebworkAppState app;
  final String areaId;
  final WebworkSmartListRef? selected;
  final ValueChanged<WebworkSmartListRef> onSelect;

  @visibleForTesting
  static ValueKey<String> entryKey(WebworkSmartListRef ref) =>
      ValueKey('webwork-smart-list-entry-${ref.key}');

  static IconData _iconOf(TomBuiltInSmartList list) => switch (list) {
    TomBuiltInSmartList.today => Icons.today,
    TomBuiltInSmartList.scheduled => Icons.calendar_month_outlined,
    TomBuiltInSmartList.flagged => Icons.flag_outlined,
    TomBuiltInSmartList.all => Icons.inbox_outlined,
    TomBuiltInSmartList.completed => Icons.check_circle_outline,
  };

  @override
  Widget build(BuildContext context) {
    final now = app.clock.now();
    final refs = [
      for (final list in TomBuiltInSmartList.values)
        WebworkSmartListRef.builtIn(list),
      for (final (locator, section) in webworkUserSmartLists(app))
        WebworkSmartListRef.section(locator, section.id),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final ref in refs)
          ListTile(
            key: entryKey(ref),
            dense: true,
            selected: ref == selected,
            leading: Icon(
              ref.builtIn == null
                  ? Icons.filter_alt_outlined
                  : _iconOf(ref.builtIn!),
              size: 18,
            ),
            title: Text(webworkSmartListTitle(app, ref)),
            trailing: Text(
              '${webworkSmartListItemsOf(app, areaId, ref, app.reminders.filtersOf(app, ref), now: now).length}',
            ),
            onTap: () => onSelect(ref),
          ),
      ],
    );
  }
}

/// The Lists tab: the smart lists, then the lists holding reminders.
class WebworkRemindersListsPanel extends StatelessWidget {
  const WebworkRemindersListsPanel({super.key, required this.app});

  final WebworkAppState app;

  static ValueKey<String> listKey(String key) =>
      ValueKey('webwork-reminders-list-$key');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.reminders, app.gathering, app.workspace]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final theme = Theme.of(context);
      final state = app.reminders;
      final lists = webworkReminderLists(app);
      return ListView(
        children: [
          const WebworkGatheringNotice(areaId: WebworkRemindersIds.area),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Text(
              textScope.text('reminders.smartListsHeadingText.label'),
              style: theme.textTheme.labelLarge,
            ),
          ),
          WebworkSmartListEntries(
            app: app,
            areaId: WebworkRemindersIds.area,
            selected: state.smartList,
            onSelect: state.showSmartList,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
            child: Text(
              textScope.text('reminders.listsHeadingText.label'),
              style: theme.textTheme.labelLarge,
            ),
          ),
          if (lists.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                textScope.text('reminders.noListsText.label'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (final list in lists)
            ListTile(
              key: listKey(list.key),
              dense: true,
              selected: state.listKey == list.key,
              leading: Icon(
                webworkListIcon(list.section),
                size: 18,
                color: webworkListColour(list.section),
              ),
              title: Text(list.section.headline),
              onTap: () => state.showList(list.key),
            ),
        ],
      );
    },
  );
}

/// The Search tab: the words the middle panel's rows must hold.
class WebworkRemindersSearchPanel extends StatefulWidget {
  const WebworkRemindersSearchPanel({super.key, required this.app});

  final WebworkAppState app;

  static const fieldKey = Key('webwork-reminders-search');

  @override
  State<WebworkRemindersSearchPanel> createState() =>
      _WebworkRemindersSearchPanelState();
}

class _WebworkRemindersSearchPanelState
    extends State<WebworkRemindersSearchPanel> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.app.reminders.query,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    return Padding(
      padding: const EdgeInsets.all(12),
      child: TextField(
        key: WebworkRemindersSearchPanel.fieldKey,
        controller: _controller,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: textScope.text('reminders.searchField.label'),
        ),
        onChanged: (text) => widget.app.reminders.query = text,
      ),
    );
  }
}

/// The middle panel: the chosen smart list, or the chosen list's
/// reminders.
class WebworkRemindersPanel extends StatelessWidget {
  const WebworkRemindersPanel({super.key, required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.reminders,
    builder: (context, _) {
      final state = app.reminders;
      final smartList = state.smartList;
      if (smartList != null) {
        return WebworkSmartListPane(
          app: app,
          areaId: WebworkRemindersIds.area,
          smartList: smartList,
          query: state.query,
        );
      }
      return WebworkReminderListPane(
        app: app,
        listKey: state.listKey!,
        query: state.query,
      );
    },
  );
}

/// A list holding reminders: its reminders, as a smart list unfiltered.
class WebworkReminderListPane extends StatelessWidget {
  const WebworkReminderListPane({
    super.key,
    required this.app,
    required this.listKey,
    this.query = '',
  });

  final WebworkAppState app;
  final String listKey;
  final String query;

  @override
  Widget build(BuildContext context) {
    final hash = listKey.lastIndexOf('#');
    return WebworkSmartListPane(
      app: app,
      areaId: WebworkRemindersIds.area,
      smartList: WebworkSmartListRef.list(
        listKey.substring(0, hash),
        listKey.substring(hash + 1),
      ),
      query: query,
    );
  }
}
