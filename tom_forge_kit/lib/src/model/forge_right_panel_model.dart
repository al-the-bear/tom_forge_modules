import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show IconData;

import '../components/forge_view.dart';
import '../kit/forge_coalesced_state_writer.dart';
import '../kit/forge_state_store.dart';

/// One subpanel of a right-panel tab: a view shown in an accordion section
/// that opens and closes.
class ForgeRightPanelSubpanel {
  const ForgeRightPanelSubpanel({required this.id, required this.view});

  /// Stable within its tab: the remembered layout is keyed by it.
  final String id;

  final ForgeView view;
}

/// One tab of a right panel, global or contributed by an area.
class ForgeRightPanelTab {
  const ForgeRightPanelTab({
    required this.id,
    required this.title,
    required this.icon,
    this.subpanels = const [],
    this.view,
    this.badge,
  }) : assert(
         view == null || subpanels.length == 0,
         'a tab is drawn whole by its view or by its subpanels',
       );

  /// Stable and unique among every tab of the panel, global and area tabs
  /// alike: the remembered layout and the badges are keyed by it.
  final String id;

  /// The tab's title, resolved by whoever contributes it.
  final String title;

  final IconData icon;

  final List<ForgeRightPanelSubpanel> subpanels;

  /// The view that fills the whole tab, instead of [subpanels]: a tab that
  /// arranges its own sections (an accordion with pinning, say).
  final ForgeView? view;

  /// The count the tab's button shows, instead of the things that arrived
  /// while another tab was in front (a global tab only): an unread count
  /// the application keeps.
  final ValueListenable<int>? badge;
}

/// What the right panel shows in one area: the tab in front, the subpanels
/// that are open and the sizes the user gave them. Subpanels are keyed
/// `<tab id>/<subpanel id>`.
@immutable
class ForgeRightPanelLayout {
  const ForgeRightPanelLayout({
    this.frontTab,
    this.openSubpanels = const {},
    this.sizes = const {},
  });

  /// Read from a stored document; null when it is not one.
  static ForgeRightPanelLayout? fromJson(Object? json) {
    if (json is! Map) return null;
    final front = json['frontTab'];
    final open = json['openSubpanels'];
    final sizes = json['sizes'];
    return ForgeRightPanelLayout(
      frontTab: front is String ? front : null,
      openSubpanels: {
        if (open is List)
          for (final key in open)
            if (key is String) key,
      },
      sizes: {
        if (sizes is Map)
          for (final entry in sizes.entries)
            if (entry.key is String && entry.value is num)
              entry.key as String: (entry.value as num).toDouble(),
      },
    );
  }

  final String? frontTab;
  final Set<String> openSubpanels;
  final Map<String, double> sizes;

  Map<String, Object?> toJson() => {
    'frontTab': frontTab,
    'openSubpanels': openSubpanels.toList()..sort(),
    'sizes': sizes,
  };

  ForgeRightPanelLayout copyWith({
    String? frontTab,
    Set<String>? openSubpanels,
    Map<String, double>? sizes,
  }) => ForgeRightPanelLayout(
    frontTab: frontTab ?? this.frontTab,
    openSubpanels: openSubpanels ?? this.openSubpanels,
    sizes: sizes ?? this.sizes,
  );

  /// The layout with only the subpanels of the tabs in [tabIds].
  ForgeRightPanelLayout only(Set<String> tabIds) => ForgeRightPanelLayout(
    frontTab: tabIds.contains(frontTab) ? frontTab : null,
    openSubpanels: {
      for (final key in openSubpanels)
        if (tabIds.contains(_tabOf(key))) key,
    },
    sizes: {
      for (final entry in sizes.entries)
        if (tabIds.contains(_tabOf(entry.key))) entry.key: entry.value,
    },
  );

  static String _tabOf(String key) => key.split('/').first;
}

/// The right panel of an application with areas: global tabs that are always
/// there (notifications, results, messaging) and tabs an area adds that show
/// only while it is the active area, after the global ones.
///
/// - **Badges.** Something arriving on a global tab while an area's tab is in
///   front ([notifyArrival]) counts on that tab's [badge] until the tab is
///   brought to front, so nothing is missed while the area's tab is read.
/// - **The layout per area.** Which tab is in front, which subpanels are open
///   and their sizes are kept per area (and once for no area). The first
///   time an area is activated its tabs stay behind and their subpanels are
///   closed, while the global tabs keep what they showed; after that the
///   area gets back the layout it was left with.
/// - **Persistence.** With a [ForgeStateStore], the layouts are written under
///   [storeKey] through a [ForgeCoalescedStateWriter] once [restore] has read
///   them back. Which area is active is the application's to keep.
///
/// The model names no application: an area is an id. `ForgeRightPanel`
/// (tom_forge_shared_ui) draws it.
class ForgeRightPanelModel extends ChangeNotifier {
  ForgeRightPanelModel({
    required List<ForgeRightPanelTab> globalTabs,
    ForgeStateStore? store,
    this.storeKey = defaultStoreKey,
  }) : globalTabs = List.unmodifiable(globalTabs),
       _writer = store == null ? null : ForgeCoalescedStateWriter(store) {
    _checkUnique(globalTabs.map((t) => t.id));
    for (final tab in globalTabs) {
      _badges[tab.id] = ValueNotifier(0);
    }
    _layouts[_noArea] = ForgeRightPanelLayout(
      frontTab: globalTabs.isEmpty ? null : globalTabs.first.id,
      openSubpanels: {
        for (final tab in globalTabs)
          for (final sub in tab.subpanels) _key(tab.id, sub.id),
      },
    );
  }

  /// The store key the layouts are kept under unless another is given.
  static const defaultStoreKey = 'forge.rightPanel.layouts';

  /// The layout key while no area is active.
  static const _noArea = '';

  final List<ForgeRightPanelTab> globalTabs;
  final String storeKey;
  final ForgeCoalescedStateWriter? _writer;

  final Map<String, List<ForgeRightPanelTab>> _areaTabs = {};
  final Map<String, ForgeRightPanelLayout> _layouts = {};
  final Map<String, ValueNotifier<int>> _badges = {};
  String? _activeArea;

  /// The area whose tabs show, or null.
  String? get activeArea => _activeArea;

  /// The tabs shown now: the global tabs, then the active area's.
  List<ForgeRightPanelTab> get tabs => [
    ...globalTabs,
    ...?_areaTabs[_activeArea],
  ];

  /// The tab in front: the active area's remembered one when it is shown,
  /// else the first tab.
  String? get frontTabId {
    final shown = tabs;
    final front = _layout.frontTab;
    if (shown.any((t) => t.id == front)) return front;
    return shown.isEmpty ? null : shown.first.id;
  }

  /// The tabs [area] adds while it is active, replacing what it added
  /// before. A tab id that a global tab or another area's tab has is refused.
  void setAreaTabs(String area, List<ForgeRightPanelTab> areaTabs) {
    if (area.isEmpty) {
      throw ArgumentError.value(area, 'area', 'an area id is not empty');
    }
    _checkUnique([
      ...globalTabs.map((t) => t.id),
      for (final entry in _areaTabs.entries)
        if (entry.key != area) ...entry.value.map((t) => t.id),
      ...areaTabs.map((t) => t.id),
    ]);
    _areaTabs[area] = List.unmodifiable(areaTabs);
    if (area == _activeArea) notifyListeners();
  }

  /// Makes [area] the active one (null: none). The first time an area is
  /// activated its tabs stay behind and their subpanels closed; the global
  /// tabs keep what they show now.
  void activateArea(String? area) {
    if (area == _activeArea) return;
    final shownBefore = _layout;
    _activeArea = area;
    _layouts.putIfAbsent(
      _layoutKey,
      () => shownBefore.only({for (final t in globalTabs) t.id}),
    );
    final front = frontTabId;
    if (front != null && _badges.containsKey(front)) _badges[front]!.value = 0;
    _changed();
  }

  /// Brings the shown tab [tabId] to front and clears its badge.
  void bringToFront(String tabId) {
    _requireShown(tabId);
    _layout = _layout.copyWith(frontTab: tabId);
    _badges[tabId]?.value = 0;
    _changed();
  }

  /// How many things arrived on the global tab [tabId] while an area's tab
  /// was in front, since it was last brought to front.
  ///
  /// A tab that brings its own [ForgeRightPanelTab.badge] answers that.
  ValueListenable<int> badge(String tabId) =>
      globalTabs.where((t) => t.id == tabId).firstOrNull?.badge ??
      _badges[tabId] ??
      (throw ArgumentError.value(tabId, 'tabId', 'not a global tab'));

  /// Something arrived on [tabId]: a global tab gets a badge while an area's
  /// tab is in front. An area's tab gets none; its area shows it.
  void notifyArrival(String tabId) {
    final badge = _badges[tabId];
    if (badge == null) return;
    final front = frontTabId;
    if (front == null || _badges.containsKey(front)) return;
    badge.value++;
  }

  /// Whether the subpanel [subpanelId] of [tabId] is open in the active
  /// area's layout.
  bool isSubpanelOpen(String tabId, String subpanelId) =>
      _layout.openSubpanels.contains(_key(tabId, subpanelId));

  void setSubpanelOpen(String tabId, String subpanelId, bool open) {
    final key = _key(tabId, subpanelId);
    if (_layout.openSubpanels.contains(key) == open) return;
    _layout = _layout.copyWith(
      openSubpanels: open
          ? {..._layout.openSubpanels, key}
          : ({..._layout.openSubpanels}..remove(key)),
    );
    _changed();
  }

  /// The size the user gave the subpanel in the active area, or null.
  double? subpanelSize(String tabId, String subpanelId) =>
      _layout.sizes[_key(tabId, subpanelId)];

  void setSubpanelSize(String tabId, String subpanelId, double size) {
    final key = _key(tabId, subpanelId);
    if (_layout.sizes[key] == size) return;
    _layout = _layout.copyWith(sizes: {..._layout.sizes, key: size});
    _changed();
  }

  /// Reads the stored layouts back (a document that is not one is ignored)
  /// and lets writes through from then on. A model disposed while the read
  /// was under way does nothing more: its application is gone.
  Future<void> restore() async {
    final writer = _writer;
    if (writer == null) return;
    final stored = await writer.read(storeKey);
    if (_disposed) return;
    if (stored is Map) {
      for (final entry in stored.entries) {
        final layout = ForgeRightPanelLayout.fromJson(entry.value);
        if (entry.key is String && layout != null) {
          _layouts[entry.key as String] = layout;
        }
      }
    }
    writer.open();
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    for (final badge in _badges.values) {
      badge.dispose();
    }
    super.dispose();
  }

  String get _layoutKey => _activeArea ?? _noArea;

  ForgeRightPanelLayout get _layout => _layouts[_layoutKey]!;

  set _layout(ForgeRightPanelLayout layout) => _layouts[_layoutKey] = layout;

  void _changed() {
    _writer?.write(storeKey, {
      for (final entry in _layouts.entries) entry.key: entry.value.toJson(),
    });
    notifyListeners();
  }

  void _requireShown(String tabId) {
    if (!tabs.any((t) => t.id == tabId)) {
      throw ArgumentError.value(tabId, 'tabId', 'not a tab shown now');
    }
  }

  static String _key(String tabId, String subpanelId) => '$tabId/$subpanelId';

  static void _checkUnique(Iterable<String> ids) {
    final seen = <String>{};
    for (final id in ids) {
      if (!seen.add(id)) {
        throw ArgumentError.value(id, 'id', 'a tab id is used twice');
      }
    }
  }
}
