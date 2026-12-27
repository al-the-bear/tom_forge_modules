import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeDimensions;

import 'area_registration.dart';
import 'harmonium.dart';

/// Where an editor goes: an area and a pane of its middle panel — the
/// placement hint `tom_area_layout` understands ([ForgeEditorHost]).
@immutable
class TomAreaPlacement {
  const TomAreaPlacement(this.areaId, {this.pane});

  final String areaId;

  /// The pane's index; null: the area's active pane.
  final int? pane;

  @override
  bool operator ==(Object other) =>
      other is TomAreaPlacement && other.areaId == areaId && other.pane == pane;

  @override
  int get hashCode => Object.hash(areaId, pane);
}

/// The left, right or bottom panel of the layout.
enum TomAreaPanel { left, bottom, right }

/// A part of the layout that can be maximized (D4 §2.6): the area's middle
/// panel (its editors), its bottom panel, or the global right panel.
enum TomAreaMaximizable { middlePanel, bottomPanel, rightPanel }

/// How a maximized part covers the window (D4 §2.6).
enum TomAreaMaximizeMode {
  /// Between the left and the right panel, from the icon bar down to the
  /// status line: the middle and the bottom panel covered.
  coverMiddle,

  /// Everything but the action bar and the status line.
  coverAll,
}

/// The regions the focus moves between (D4 §2.8), in their order.
enum TomAreaRegion { actionBar, left, middle, bottom, right }

/// One pane of an area's middle panel: its editors as a tab row, the one in
/// front and its share of the panel's width.
class TomAreaPane {
  TomAreaPane({this.weight = 1});

  /// Its share of the middle panel's width.
  double weight;

  /// Its editors, in tab order.
  final List<ForgeEditor> editors = [];

  /// The index of the editor in front.
  int active = 0;

  /// The editor in front, or null for an empty pane.
  ForgeEditor? get activeEditor =>
      editors.isEmpty ? null : editors[active.clamp(0, editors.length - 1)];
}

/// What one area keeps while another is shown, and across restarts.
class _AreaState {
  String? leftTab;
  double leftWidth = ForgeDimensions.leftPanelDefaultWidth;
  bool leftShown = true;
  String? bottomTab;
  double bottomHeight = ForgeDimensions.bottomPanelDefaultHeight;
  bool bottomShown = false;
  final Map<String, TomHarmoniumLayout> harmoniums = {};
  final List<TomAreaPane> panes = [TomAreaPane()];
  int activePane = 0;

  /// The area's maximized part (its middle or bottom panel) and how.
  TomAreaMaximizable? maximized;
  TomAreaMaximizeMode? maximizeMode;
}

/// The state of a `TomAreaLayout`: the areas an application registered, the
/// one on show, every area's panels and panes, the global right panel — and
/// the kit's editor host ([ForgeEditorHost]): a kit editor is shown in an
/// area's middle panel, in the pane its placement hint ([TomAreaPlacement])
/// names, else in the active area's active pane.
///
/// **Switching areas** opens and closes nothing: each area keeps its left
/// tab, panes, editors, bottom panel and their sizes, and gets them back
/// when it is shown again. The right panel is one across areas
/// ([rightPanel]); an area's own right tabs show while it is active.
///
/// **Persistence.** After [restore] has read the stored layout back, every
/// change is written once per gesture through a [ForgeCoalescedStateWriter]
/// to the store [restore] was given: [layoutKey] (the area on show, each
/// area's panels and panes, the pinned entries' tabs, the right panel's
/// width and shown state), [areaBarKey] (the action bar's order and hidden
/// areas) and the right panel's own layouts
/// ([ForgeRightPanelModel.defaultStoreKey]). Nothing is written before the
/// restore: the empty layout a start begins with never overwrites the one it
/// is about to restore. An area the stored layout names that is not
/// registered keeps its entry unused.
class TomAreaLayoutController extends ChangeNotifier
    implements ForgeEditorHost {
  TomAreaLayoutController({
    required List<TomAreaRegistration> areas,
    this.configuration,
    this.account,
    List<ForgeRightPanelTab> rightTabs = const [],
    this.editorFor,
    this.confirmClose,
    this.homeAreaOf,
    this.layoutKey = defaultLayoutKey,
    this.areaBarKey = defaultAreaBarKey,
  }) : areas = List.unmodifiable(areas) {
    final ids = <String>{};
    for (final area in areas) {
      if (!ids.add(area.id)) {
        throw ArgumentError.value(area.id, 'areas', 'registered twice');
      }
      _states[area.id] = _AreaState();
    }
    if (areas.isEmpty) {
      throw ArgumentError.value(areas, 'areas', 'at least one area');
    }
    _order = [for (final area in areas) area.id];
    _activeAreaId = areas.first.id;
    for (final area in areas) {
      if (area.middle case TomAreaCustomMiddle(:final editor?)) {
        void follow() {
          if (!_disposed && _activeAreaId == area.id) {
            _activeEditor.value = editor.value;
          }
        }

        editor.addListener(follow);
        _middleEditors.add((editor, follow));
      }
    }
    rightPanel = ForgeRightPanelModel(globalTabs: rightTabs, store: _store);
    for (final area in areas) {
      if (area.rightTabs.isNotEmpty) {
        rightPanel.setAreaTabs(area.id, area.rightTabs);
      }
    }
    rightPanel.activateArea(_activeAreaId);
    rightPanel.addListener(notifyListeners);
  }

  /// The key the layout is stored under unless another is given.
  static const defaultLayoutKey = 'workspaceLayout';

  /// The key the action bar's order and hidden areas are stored under unless
  /// another is given.
  static const defaultAreaBarKey = 'areaBar';

  /// The most panes a middle panel holds (D4 §2.2).
  static const maxPanes = 4;

  /// The left and right panels' width before anybody drags them.
  static const defaultSideWidth = ForgeDimensions.leftPanelDefaultWidth;

  /// The left and right panels' width range in logical pixels.
  static const minSideWidth = 180.0;
  static const maxSideWidth = 640.0;

  /// The bottom panel's smallest height in logical pixels.
  static const minBottomHeight = 80.0;

  /// A pane's smallest width in logical pixels (D4 §2.2).
  static const minPaneWidth = 96.0;

  /// The areas, in registration order.
  final List<TomAreaRegistration> areas;

  /// The pinned configuration entry, or null for none.
  final TomPinnedArea? configuration;

  /// The pinned account entry, or null for none.
  final TomPinnedArea? account;

  /// Opens a resource in the editor the application chooses for it
  /// ([openEditorFor], and the restore of the panes); null: the host opens
  /// nothing by resource.
  final Future<ForgeEditor?> Function(Uri uri)? editorFor;

  /// Asked before an editor closes ([closeEditor]); false keeps it open (the
  /// user kept its unsaved changes). Null: editors close.
  final Future<bool> Function(ForgeEditor editor)? confirmClose;

  /// The area an editor's item belongs to (a calendar entry's, a todo's),
  /// or null when it belongs wherever it is open (D4 §2.2). An editor open
  /// in another area's panes carries a button that moves it home
  /// ([moveToHomeArea]).
  final String? Function(ForgeEditor editor)? homeAreaOf;

  final String layoutKey;
  final String areaBarKey;

  /// The layout's own widgets: the side panels and the parts that can be
  /// maximized keep their state while they move between their place, the
  /// maximized cover and the narrow window's overlay (one key each, never
  /// shown twice).
  final GlobalKey leftContentKey = GlobalKey(debugLabel: 'tom.area.left');
  final GlobalKey middleContentKey = GlobalKey(debugLabel: 'tom.area.middle');
  final GlobalKey bottomContentKey = GlobalKey(debugLabel: 'tom.area.bottom');
  final GlobalKey rightContentKey = GlobalKey(debugLabel: 'tom.area.right');

  /// The focus of each region (D4 §2.8), held by the layout's widgets.
  late final Map<TomAreaRegion, FocusNode> regionNodes = {
    for (final region in TomAreaRegion.values)
      region: FocusNode(
        debugLabel: 'tom.area.region.${region.name}',
        skipTraversal: true,
      ),
  };

  /// The global right panel: its global tabs and the active area's.
  late final ForgeRightPanelModel rightPanel;

  final _LateStateStore _store = _LateStateStore();
  late final ForgeCoalescedStateWriter _writer = ForgeCoalescedStateWriter(
    _store,
  );
  final Map<String, _AreaState> _states = {};
  final Map<TomPinnedAreaKind, String> _pinnedTabs = {};
  final Map<String, TomHarmoniumLayout> _pinnedHarmoniums = {};

  /// The right panel's harmoniums, by tab: global like the panel (D4 §2.10),
  /// not per area.
  final Map<String, TomHarmoniumLayout> _rightHarmoniums = {};
  final Map<String, Object?> _unknownAreas = {};
  final ValueNotifier<ForgeEditor?> _activeEditor = ValueNotifier(null);
  late List<String> _order;
  final Set<String> _hidden = {};
  late String _activeAreaId;
  TomPinnedAreaKind? _pinnedShown;
  double _rightWidth = ForgeDimensions.rightPanelDefaultWidth;
  bool _rightShown = true;
  TomAreaMaximizeMode? _rightMaximized;
  TomAreaPanel? _overlay;
  bool _restored = false;
  final List<Listenable> _middleListeners = [];

  // ── Areas ──────────────────────────────────────────────────────────────

  /// Whether [restore] has finished.
  bool get isRestored => _restored;

  /// Every registered area's id in the action bar's order, hidden ones
  /// included.
  List<String> get areaOrder => List.unmodifiable(_order);

  /// The areas the user hid from the action bar.
  Set<String> get hiddenAreas => Set.unmodifiable(_hidden);

  /// The registered area [id], or null.
  TomAreaRegistration? areaById(String id) =>
      areas.where((a) => a.id == id).firstOrNull;

  /// Whether [area] is there now: available, and not graded `none`.
  bool isOffered(TomAreaRegistration area) =>
      (area.available?.call() ?? true) &&
      (area.grade?.call() ?? TomAuthState.full).isVisible;

  /// The areas the action bar shows, in its order: offered and not hidden.
  List<TomAreaRegistration> get visibleAreas => [
    for (final id in _order)
      if (!_hidden.contains(id))
        if (areaById(id) case final area? when isOffered(area)) area,
  ];

  /// The areas the user hid that are offered: what "show" offers.
  List<TomAreaRegistration> get hiddenOfferedAreas => [
    for (final id in _order)
      if (_hidden.contains(id))
        if (areaById(id) case final area? when isOffered(area)) area,
  ];

  /// The area on show (its middle and bottom panels show even while a
  /// pinned entry has the left panel).
  TomAreaRegistration get activeArea {
    final area = areaById(_activeAreaId);
    if (area != null && isOffered(area)) return area;
    // The area on show went away (graded none, no longer available): the
    // first offered one takes its place.
    return areas.where(isOffered).firstOrNull ?? areas.first;
  }

  /// The pinned entry showing in the left panel, or null.
  TomPinnedAreaKind? get pinnedShown => _pinnedShown;

  /// The pinned entry [kind]'s registration, or null.
  TomPinnedArea? pinned(TomPinnedAreaKind kind) => switch (kind) {
    TomPinnedAreaKind.configuration => configuration,
    TomPinnedAreaKind.account => account,
  };

  /// Shows area [id]: its left, middle and bottom panels as it left them.
  /// Choosing the area on show again hides its left panel, and once more
  /// shows it. A pinned entry showing gives the left panel back.
  void selectArea(String id) {
    final area = areaById(id);
    if (area == null || !isOffered(area)) return;
    if (_pinnedShown != null) {
      _pinnedShown = null;
      if (_activeAreaId != id) _activeAreaId = id;
      _stateOf(id).leftShown = true;
    } else if (_activeAreaId == id) {
      final state = _stateOf(id);
      state.leftShown = !state.leftShown;
    } else {
      _activeAreaId = id;
    }
    rightPanel.activateArea(id);
    _activeEditor.value = _frontEditorOf(id);
    _changed();
  }

  /// Shows the pinned entry [kind] in the left panel (the middle and bottom
  /// panels keep the area on show), or gives the left panel back to the area
  /// when it already shows.
  void showPinned(TomPinnedAreaKind kind) {
    if (pinned(kind) == null) return;
    _pinnedShown = _pinnedShown == kind ? null : kind;
    _changed();
  }

  /// Hides area [id]'s entry from the action bar; it stays reachable by its
  /// shortcut and the commands.
  void hideArea(String id) {
    if (!_order.contains(id) || !_hidden.add(id)) return;
    _areaBarChanged();
  }

  /// Puts area [id]'s entry back at its place.
  void showArea(String id) {
    if (!_hidden.remove(id)) return;
    _areaBarChanged();
  }

  /// Moves area [id]'s entry to [index] of the action bar's order.
  void moveArea(String id, int index) {
    final from = _order.indexOf(id);
    if (from < 0) return;
    _order.removeAt(from);
    _order.insert(index.clamp(0, _order.length), id);
    _areaBarChanged();
  }

  // ── Panels ─────────────────────────────────────────────────────────────

  /// The tabs the left panel shows now: the pinned entry's, else the active
  /// area's — the available ones.
  List<TomAreaTab> get leftTabs => [
    for (final tab in switch (_pinnedShown) {
      final kind? => pinned(kind)!.tabs,
      null => activeArea.leftTabs,
    })
      if (tab.isAvailable) tab,
  ];

  /// The id of the left tab in front now.
  String? get leftTabId {
    final tabs = leftTabs;
    final chosen = switch (_pinnedShown) {
      final kind? => _pinnedTabs[kind],
      null => _stateOf(activeArea.id).leftTab,
    };
    if (tabs.any((t) => t.id == chosen)) return chosen;
    return tabs.firstOrNull?.id;
  }

  /// The id of the left tab in front in area [areaId] (shown or not).
  String? leftTabIdOfArea(String areaId) {
    final tabs = [
      for (final tab in areaById(areaId)?.leftTabs ?? const <TomAreaTab>[])
        if (tab.isAvailable) tab,
    ];
    final chosen = _stateOf(areaId).leftTab;
    if (tabs.any((t) => t.id == chosen)) return chosen;
    return tabs.firstOrNull?.id;
  }

  /// The id of the left tab in front in the pinned entry [kind].
  String? leftTabIdOfPinned(TomPinnedAreaKind kind) {
    final tabs = [
      for (final tab in pinned(kind)?.tabs ?? const <TomAreaTab>[])
        if (tab.isAvailable) tab,
    ];
    final chosen = _pinnedTabs[kind];
    if (tabs.any((t) => t.id == chosen)) return chosen;
    return tabs.firstOrNull?.id;
  }

  /// The id of the bottom tab in front in area [areaId] (shown or not).
  String? bottomTabIdOfArea(String areaId) {
    final tabs = [
      for (final tab in areaById(areaId)?.bottomTabs ?? const <TomAreaTab>[])
        if (tab.isAvailable) tab,
    ];
    final chosen = _stateOf(areaId).bottomTab;
    if (tabs.any((t) => t.id == chosen)) return chosen;
    return tabs.firstOrNull?.id;
  }

  /// Brings the left tab [tabId] to front.
  void selectLeftTab(String tabId) {
    switch (_pinnedShown) {
      case final kind?:
        _pinnedTabs[kind] = tabId;
      case null:
        _stateOf(activeArea.id).leftTab = tabId;
    }
    _changed();
  }

  /// Whether the left panel shows (a pinned entry always shows it).
  bool get isLeftShown =>
      _pinnedShown != null || _stateOf(activeArea.id).leftShown;

  /// The left panel's width as stored (the layout draws it at most half the
  /// window).
  double get leftWidth => _stateOf(activeArea.id).leftWidth;

  set leftWidth(double width) {
    final next = width.clamp(minSideWidth, maxSideWidth).toDouble();
    final state = _stateOf(activeArea.id);
    if (next == state.leftWidth) return;
    state.leftWidth = next;
    _changed();
  }

  /// Hides or shows the active area's left panel.
  void toggleLeftPanel() {
    if (_pinnedShown != null) {
      _pinnedShown = null;
    } else {
      final state = _stateOf(activeArea.id);
      state.leftShown = !state.leftShown;
    }
    _changed();
  }

  /// The active area's bottom tabs that are available.
  List<TomAreaTab> get bottomTabs => [
    for (final tab in activeArea.bottomTabs)
      if (tab.isAvailable) tab,
  ];

  /// The id of the bottom tab in front.
  String? get bottomTabId {
    final tabs = bottomTabs;
    final chosen = _stateOf(activeArea.id).bottomTab;
    if (tabs.any((t) => t.id == chosen)) return chosen;
    return tabs.firstOrNull?.id;
  }

  /// Brings the bottom tab [tabId] to front, showing the panel.
  void selectBottomTab(String tabId) {
    final state = _stateOf(activeArea.id);
    state
      ..bottomTab = tabId
      ..bottomShown = true;
    _changed();
  }

  /// Whether the active area's bottom panel shows.
  bool get isBottomShown => _stateOf(activeArea.id).bottomShown;

  /// The bottom panel's height as stored (drawn at most half the window).
  double get bottomHeight => _stateOf(activeArea.id).bottomHeight;

  set bottomHeight(double height) {
    final next = height < minBottomHeight ? minBottomHeight : height;
    final state = _stateOf(activeArea.id);
    if (next == state.bottomHeight) return;
    state.bottomHeight = next;
    _changed();
  }

  /// The command of a bottom tab (D4 §2.11): shows the panel on [tabId], or
  /// hides it when it already shows that tab in front.
  void toggleBottomTab(String tabId) {
    final state = _stateOf(activeArea.id);
    if (state.bottomShown && bottomTabId == tabId) {
      state.bottomShown = false;
      _changed();
      return;
    }
    selectBottomTab(tabId);
  }

  /// Hides or shows the active area's bottom panel.
  void toggleBottomPanel() {
    final state = _stateOf(activeArea.id);
    state.bottomShown = !state.bottomShown;
    _changed();
  }

  /// Whether the right panel shows.
  bool get isRightShown => _rightShown;

  /// The right panel's width as stored (drawn at most half the window).
  double get rightWidth => _rightWidth;

  set rightWidth(double width) {
    final next = width.clamp(minSideWidth, maxSideWidth).toDouble();
    if (next == _rightWidth) return;
    _rightWidth = next;
    _changed();
  }

  bool _rightReveal = false;

  /// Brings the right panel's [tabId] to front and shows the panel — over
  /// the middle panel when a narrow window collapsed it (D4 §2.8): what an
  /// application does when something there asks for the user (an urgent
  /// notification, D4 §2.10).
  void revealRightTab(String tabId) {
    rightPanel.bringToFront(tabId);
    _rightShown = true;
    _rightReveal = true;
    _changed();
  }

  /// For the layout: whether a [revealRightTab] waits to open a collapsed
  /// right panel; answered once.
  bool takeRightReveal() {
    final reveal = _rightReveal;
    _rightReveal = false;
    return reveal;
  }

  /// Hides or shows the right panel.
  void toggleRightPanel() {
    _rightShown = !_rightShown;
    _changed();
  }

  /// Hides or shows [panel].
  void togglePanel(TomAreaPanel panel) => switch (panel) {
    TomAreaPanel.left => toggleLeftPanel(),
    TomAreaPanel.bottom => toggleBottomPanel(),
    TomAreaPanel.right => toggleRightPanel(),
  };

  /// The layout of the harmonium [tab] of [panel] in area [areaId] (default
  /// the area on show), or of the pinned entry [pinnedKind]'s left tab; its
  /// first section open until the user changes it.
  TomHarmoniumLayout harmonium(
    TomAreaPanel panel,
    TomAreaTab tab, {
    String? areaId,
    TomPinnedAreaKind? pinnedKind,
  }) {
    final (map, key) = _harmoniumSlot(panel, tab.id, areaId, pinnedKind);
    return map[key] ??
        TomHarmoniumLayout.initial([for (final s in tab.sections) s.id]);
  }

  /// Sets what [harmonium] answers.
  void setHarmonium(
    TomAreaPanel panel,
    TomAreaTab tab,
    TomHarmoniumLayout layout, {
    String? areaId,
    TomPinnedAreaKind? pinnedKind,
  }) {
    final (map, key) = _harmoniumSlot(panel, tab.id, areaId, pinnedKind);
    if (map[key] == layout) return;
    map[key] = layout;
    _changed();
  }

  /// Where a harmonium's layout is kept: a pinned entry's beside the areas
  /// (it belongs to none), a global right-panel tab's with the right panel,
  /// an area's in its state, under the panel and tab.
  (Map<String, TomHarmoniumLayout>, String) _harmoniumSlot(
    TomAreaPanel panel,
    String tabId,
    String? areaId,
    TomPinnedAreaKind? pinnedKind,
  ) => pinnedKind != null
      ? (_pinnedHarmoniums, '${pinnedKind.name}/$tabId')
      : panel == TomAreaPanel.right && areaId == null
      ? (_rightHarmoniums, tabId)
      : (_stateOf(areaId ?? activeArea.id).harmoniums, '${panel.name}/$tabId');

  // ── Panes and editors ──────────────────────────────────────────────────

  /// The panes of area [areaId]'s middle panel (for an area that draws its
  /// own middle panel, an unused single pane).
  List<TomAreaPane> panesOf(String areaId) =>
      List.unmodifiable(_stateOf(areaId).panes);

  /// The index of area [areaId]'s active pane.
  int activePaneIndexOf(String areaId) => _stateOf(areaId).activePane;

  /// The editor area [areaId] shows in front: its custom middle panel's
  /// editor ([TomAreaCustomMiddle.editor]), else its active pane's.
  ForgeEditor? _frontEditorOf(String areaId) {
    for (final area in areas) {
      if (area.id == areaId && area.middle is TomAreaCustomMiddle) {
        final editor = (area.middle as TomAreaCustomMiddle).editor;
        if (editor != null) return editor.value;
      }
    }
    return activePaneOf(areaId)?.activeEditor;
  }

  final List<(ValueListenable<ForgeEditor?>, VoidCallback)> _middleEditors = [];

  /// Area [areaId]'s active pane, or null for an unknown area.
  TomAreaPane? activePaneOf(String areaId) {
    final state = _states[areaId];
    if (state == null) return null;
    return state.panes[state.activePane.clamp(0, state.panes.length - 1)];
  }

  /// The editor the user works in: the active area's active pane's front
  /// editor. The application feeds it to the kit's state
  /// (`ForgeEditorStateSink`).
  ValueListenable<ForgeEditor?> get activeEditor => _activeEditor;

  /// Makes pane [index] of the active area the active one.
  void activatePane(int index) {
    final state = _stateOf(activeArea.id);
    if (index < 0 || index >= state.panes.length) return;
    if (state.activePane == index) return;
    state.activePane = index;
    _activeEditor.value = state.panes[index].activeEditor;
    _changed();
  }

  /// Opens a new pane right of the active one, with [editor] when given
  /// (moved from where it is). Refused (false) at [maxPanes] panes or in an
  /// area that draws its own middle panel.
  bool splitRight({ForgeEditor? editor, String? areaId}) {
    final id = areaId ?? activeArea.id;
    if (!_states.containsKey(id)) return false;
    return split(_stateOf(id).activePane, areaId: id, editor: editor);
  }

  /// Splits pane [paneIndex] of area [areaId] (default the active area): a
  /// new pane right of it, or left of it when [before], taking half of its
  /// width (the other panes keep theirs), holding [editor] (moved from where
  /// it is) when given. Refused (false) at [maxPanes] panes or in an area
  /// that draws its own middle panel.
  bool split(
    int paneIndex, {
    String? areaId,
    ForgeEditor? editor,
    bool before = false,
  }) {
    final id = areaId ?? activeArea.id;
    if (areaById(id)?.middle is! TomAreaPanes) return false;
    final state = _stateOf(id);
    if (state.panes.length >= maxPanes) return false;
    if (paneIndex < 0 || paneIndex >= state.panes.length) return false;
    final source = state.panes[paneIndex];
    final half = source.weight / 2;
    source.weight = half;
    final pane = TomAreaPane(weight: half);
    state.panes.insert(before ? paneIndex : paneIndex + 1, pane);
    if (editor != null) {
      _detach(editor, keepEmptyPane: pane);
      pane.editors.add(editor);
    }
    state.activePane = state.panes.indexOf(pane);
    if (id == activeArea.id) _activeEditor.value = pane.activeEditor;
    _changed();
    return true;
  }

  /// Moves [editor] to pane [paneIndex] of area [areaId], at [index] of its
  /// tab row (the end when null), and brings it to front there.
  void moveEditor(
    ForgeEditor editor, {
    required String areaId,
    required int paneIndex,
    int? index,
  }) {
    final state = _stateOf(areaId);
    if (paneIndex < 0 || paneIndex >= state.panes.length) return;
    final target = state.panes[paneIndex];
    final from = target.editors.indexOf(editor);
    _detach(editor, keepEmptyPane: target);
    final at = (index == null || index > target.editors.length)
        ? target.editors.length
        : (from >= 0 && from < index ? index - 1 : index);
    target.editors.insert(at.clamp(0, target.editors.length), editor);
    target.active = target.editors.indexOf(editor);
    state.activePane = state.panes.indexOf(target);
    if (areaId == activeArea.id) _activeEditor.value = editor;
    _changed();
  }

  /// Gives [delta] logical pixels of width from the pane right of separator
  /// [separator] (the one between panes `separator - 1` and `separator`) to
  /// the one left of it, in a middle panel [width] wide; neither goes below
  /// [minPaneWidth] (or half the pair, where the pair is narrower).
  void resizePanes(int separator, double delta, double width) {
    final state = _stateOf(activeArea.id);
    if (separator <= 0 || separator >= state.panes.length || width <= 0) {
      return;
    }
    final left = state.panes[separator - 1];
    final right = state.panes[separator];
    final total = state.panes.fold<double>(0, (sum, p) => sum + p.weight);
    final pairWeight = left.weight + right.weight;
    final pairWidth = pairWeight / total * width;
    final min = pairWidth < 2 * minPaneWidth ? pairWidth / 2 : minPaneWidth;
    final leftWidth = (left.weight / total * width + delta)
        .clamp(min, pairWidth - min)
        .toDouble();
    left.weight = leftWidth / pairWidth * pairWeight;
    right.weight = pairWeight - left.weight;
    _changed();
  }

  /// Where [editor] is shown: its area and pane, or null.
  TomAreaPlacement? placementOf(ForgeEditor editor) {
    for (final entry in _states.entries) {
      for (var i = 0; i < entry.value.panes.length; i++) {
        if (entry.value.panes[i].editors.contains(editor)) {
          return TomAreaPlacement(entry.key, pane: i);
        }
      }
    }
    return null;
  }

  /// Every editor shown, in every area.
  Iterable<ForgeEditor> get editors => [
    for (final state in _states.values)
      for (final pane in state.panes) ...pane.editors,
  ];

  @override
  Future<void> showEditor(
    ForgeEditor editor, {
    bool focus = true,
    Object? placement,
  }) async {
    final existing = placementOf(editor);
    if (existing != null && placement == null) {
      bringToFront(editor);
      return;
    }
    final (areaId, paneIndex) = _placeFor(placement);
    final state = _stateOf(areaId);
    moveEditor(
      editor,
      areaId: areaId,
      paneIndex: paneIndex ?? state.activePane,
    );
    if (focus && areaId != _activeAreaId) selectArea(areaId);
  }

  @override
  Future<bool> closeEditor(ForgeEditor editor) async {
    if (placementOf(editor) == null) return false;
    final confirm = confirmClose;
    if (confirm != null && !await confirm(editor)) return false;
    _detach(editor);
    _activeEditor.value = _frontEditorOf(activeArea.id);
    _changed();
    return true;
  }

  /// Says that [editor]'s own state (`ForgeEditor.saveState`) changed, so the
  /// layout is written again.
  void editorStateChanged(ForgeEditor editor) {
    if (placementOf(editor) != null) _changed();
  }

  /// Takes [editor] out of the layout at once, without asking: for an editor
  /// whose subject went away (its document closed), where [closeEditor]'s
  /// question has nothing left to guard. False when it was not shown.
  bool removeEditor(ForgeEditor editor) {
    if (placementOf(editor) == null) return false;
    _detach(editor);
    _activeEditor.value = _frontEditorOf(activeArea.id);
    _changed();
    return true;
  }

  @override
  void bringToFront(ForgeEditor editor) {
    final at = placementOf(editor);
    if (at == null) return;
    final state = _stateOf(at.areaId);
    final pane = state.panes[at.pane!];
    pane.active = pane.editors.indexOf(editor);
    state.activePane = at.pane!;
    if (at.areaId != _activeAreaId) {
      _activeAreaId = at.areaId;
      _pinnedShown = null;
      rightPanel.activateArea(at.areaId);
    }
    _activeEditor.value = editor;
    _changed();
  }

  @override
  Future<ForgeEditor?> openEditorFor(Uri uri, {Object? placement}) async {
    for (final editor in editors) {
      if (editor.uri == uri) {
        if (placement == null) {
          bringToFront(editor);
        } else {
          await showEditor(editor, placement: placement);
        }
        return editor;
      }
    }
    final editor = await editorFor?.call(uri);
    if (editor == null) return null;
    await showEditor(editor, placement: placement);
    return editor;
  }

  /// The area and pane a placement hint names, or the layout's choice: the
  /// active area's active pane when it holds panes, else the first offered
  /// area in the action bar's order that does.
  (String, int?) _placeFor(Object? placement) {
    if (placement is TomAreaPlacement &&
        areaById(placement.areaId)?.middle is TomAreaPanes) {
      final panes = _stateOf(placement.areaId).panes.length;
      final pane = placement.pane;
      return (
        placement.areaId,
        pane != null && pane >= 0 && pane < panes ? pane : null,
      );
    }
    if (activeArea.middle is TomAreaPanes) return (activeArea.id, null);
    for (final id in _order) {
      final area = areaById(id);
      if (area != null && isOffered(area) && area.middle is TomAreaPanes) {
        return (id, null);
      }
    }
    throw StateError(
      'No area of this layout shows editors: every registered area draws its '
      'own middle panel (TomAreaCustomMiddle).',
    );
  }

  /// Takes [editor] out of the pane it is in; a pane left empty goes, unless
  /// it is its area's only pane or [keepEmptyPane].
  void _detach(ForgeEditor editor, {TomAreaPane? keepEmptyPane}) {
    for (final state in _states.values) {
      for (var i = 0; i < state.panes.length; i++) {
        final pane = state.panes[i];
        final at = pane.editors.indexOf(editor);
        if (at < 0) continue;
        pane.editors.removeAt(at);
        if (pane.active >= pane.editors.length) {
          pane.active = pane.editors.isEmpty ? 0 : pane.editors.length - 1;
        } else if (at < pane.active) {
          pane.active -= 1;
        }
        if (pane.editors.isEmpty &&
            state.panes.length > 1 &&
            !identical(pane, keepEmptyPane)) {
          state.panes.removeAt(i);
          final next = i < state.panes.length ? state.panes[i] : null;
          // The removed pane's width goes to its neighbour.
          (next ?? state.panes[i - 1]).weight += pane.weight;
          if (state.activePane >= state.panes.length) {
            state.activePane = state.panes.length - 1;
          } else if (state.activePane > i) {
            state.activePane -= 1;
          }
        }
        return;
      }
    }
  }

  // ── Maximizing ─────────────────────────────────────────────────────────

  /// The part maximized now, or null: the right panel's maximized state is
  /// global, the middle and bottom panel's the active area's; a part that
  /// is not shown is not maximized.
  TomAreaMaximizable? get maximized {
    if (_rightMaximized != null && _rightShown && rightPanel.tabs.isNotEmpty) {
      return TomAreaMaximizable.rightPanel;
    }
    final state = _stateOf(activeArea.id);
    return switch (state.maximized) {
      TomAreaMaximizable.bottomPanel
          when !state.bottomShown || bottomTabs.isEmpty =>
        null,
      final part => part,
    };
  }

  /// How the [maximized] part covers the window; null when none is.
  TomAreaMaximizeMode? get maximizeMode => switch (maximized) {
    null => null,
    TomAreaMaximizable.rightPanel => _rightMaximized,
    _ => _stateOf(activeArea.id).maximizeMode,
  };

  /// Whether [part] is maximized now in [mode].
  bool isMaximized(TomAreaMaximizable part, TomAreaMaximizeMode mode) =>
      maximized == part && maximizeMode == mode;

  /// Maximizes [part] in [mode] (D4 §2.6); the same part and mode again
  /// restores the layout. The right panel's state is global; the middle and
  /// bottom panel's belong to the active area and come back with it. One
  /// part is maximized at a time.
  void maximize(TomAreaMaximizable part, TomAreaMaximizeMode mode) {
    if (isMaximized(part, mode)) {
      restoreMaximized();
      return;
    }
    final state = _stateOf(activeArea.id);
    if (part == TomAreaMaximizable.rightPanel) {
      _rightMaximized = mode;
      _rightShown = true;
    } else {
      _rightMaximized = null;
      state
        ..maximized = part
        ..maximizeMode = mode;
      if (part == TomAreaMaximizable.bottomPanel) state.bottomShown = true;
    }
    _overlay = null;
    _changed();
  }

  /// Maximizes the part that holds the focus in [mode] (the bottom or the
  /// right panel, else the middle panel); pressed again, restores.
  void maximizeFocused(TomAreaMaximizeMode mode) {
    final shown = maximized;
    final part = switch (focusedRegion) {
      TomAreaRegion.bottom => TomAreaMaximizable.bottomPanel,
      TomAreaRegion.right => TomAreaMaximizable.rightPanel,
      // A maximized part keeps the key even where the focus left it.
      _ => shown ?? TomAreaMaximizable.middlePanel,
    };
    maximize(part, mode);
  }

  /// Puts the maximized part back in its place.
  void restoreMaximized() {
    switch (maximized) {
      case null:
        return;
      case TomAreaMaximizable.rightPanel:
        _rightMaximized = null;
      case _:
        _stateOf(activeArea.id)
          ..maximized = null
          ..maximizeMode = null;
    }
    _changed();
  }

  // ── Narrow windows ─────────────────────────────────────────────────────

  /// The collapsed side panel open over the middle panel (D4 §2.8), or
  /// null. Not stored: a restart starts with none open.
  TomAreaPanel? get overlayPanel => _overlay;

  /// Opens the collapsed [panel] over the middle panel, or closes it when it
  /// is already open.
  void toggleOverlay(TomAreaPanel panel) {
    _overlay = _overlay == panel ? null : panel;
    notifyListeners();
  }

  /// Opens the collapsed [panel] over the middle panel.
  void openOverlay(TomAreaPanel panel) {
    if (_overlay == panel) return;
    _overlay = panel;
    notifyListeners();
  }

  /// Closes the side panel open over the middle panel.
  void closeOverlay() {
    if (_overlay == null) return;
    _overlay = null;
    notifyListeners();
  }

  // ── Focus regions ──────────────────────────────────────────────────────

  /// The region holding the focus now, or null.
  TomAreaRegion? get focusedRegion {
    for (final entry in regionNodes.entries) {
      if (entry.value.hasFocus) return entry.key;
    }
    return null;
  }

  /// Whether [region] is on screen and takes the focus now: built by the
  /// layout, and not hidden or covered (the layout excludes those from the
  /// focus).
  bool isRegionShown(TomAreaRegion region) {
    final node = regionNodes[region]!;
    return (node.context?.mounted ?? false) && node.canRequestFocus;
  }

  /// Moves the focus into [region]: its first control that takes the focus,
  /// else the region itself. False when the region is not shown.
  bool focusRegion(TomAreaRegion region) {
    final node = regionNodes[region]!;
    if (!isRegionShown(region)) return false;
    for (final child in node.descendants) {
      if (child.canRequestFocus && !child.skipTraversal) {
        child.requestFocus();
        return true;
      }
    }
    node.requestFocus();
    return true;
  }

  /// Moves the focus to the next region shown ([forward]) or the previous
  /// one, in the order action bar, left, middle, bottom, right, wrapping.
  bool focusNextRegion({bool forward = true}) {
    const order = TomAreaRegion.values;
    final current = focusedRegion;
    final start = current == null
        ? (forward ? -1 : order.length)
        : order.indexOf(current);
    for (var step = 1; step <= order.length; step++) {
      final index = (start + (forward ? step : -step)) % order.length;
      if (focusRegion(order[index])) return true;
    }
    return false;
  }

  // ── Items from another area ────────────────────────────────────────────

  /// The area [editor]'s item belongs to when that is not the area it is
  /// open in and that area shows editors ([homeAreaOf]); else null.
  TomAreaRegistration? homeAreaOfEditor(ForgeEditor editor) {
    final id = homeAreaOf?.call(editor);
    final at = placementOf(editor);
    if (id == null || at == null || id == at.areaId) return null;
    final area = areaById(id);
    if (area == null || !isOffered(area) || area.middle is! TomAreaPanes) {
      return null;
    }
    return area;
  }

  /// Moves [editor] to the area its item belongs to (D4 §2.2): there in the
  /// active pane, that area shown, the editor's own state (scroll position,
  /// selection) kept. When that area already has the item open, its tab
  /// comes to front and [editor] closes, so one area never holds two tabs
  /// of one item.
  Future<void> moveToHomeArea(ForgeEditor editor) async {
    final home = homeAreaOfEditor(editor);
    if (home == null) return;
    final state = _stateOf(home.id);
    for (final pane in state.panes) {
      for (final other in pane.editors) {
        if (!identical(other, editor) && other.uri == editor.uri) {
          removeEditor(editor);
          bringToFront(other);
          return;
        }
      }
    }
    await showEditor(editor, placement: TomAreaPlacement(home.id));
    bringToFront(editor);
  }

  // ── Persistence ────────────────────────────────────────────────────────

  /// Reads the stored layout back from [store] — the action bar, every
  /// area's panels and panes (each pane's editors reopened through
  /// [editorFor]), each middle panel's own state, the right panel — and
  /// writes every change to it from then on. Without a store the layout is
  /// kept for the run only. A later call (a host that binds its store after
  /// starting without one) reads that store back the same way; nothing is
  /// written while it reads.
  Future<void> restore({ForgeStateStore? store}) async {
    if (_disposed) return;
    _restored = false;
    for (final listenable in _middleListeners) {
      listenable.removeListener(_middleChanged);
    }
    _middleListeners.clear();
    // What was written before goes to the store it was written for, never to
    // the one about to be read.
    await _writer.flushed();
    if (_disposed) return;
    _store.target = store;
    if (store != null) {
      _readAreaBar(await _writer.read(areaBarKey));
      if (_disposed) return;
      await _readLayout(await _writer.read(layoutKey));
      if (_disposed) return;
    }
    for (final area in areas) {
      final middle = area.middle;
      for (final state in [
        ?area.state,
        if (middle is TomAreaCustomMiddle) ?middle.state,
      ]) {
        if (store == null) await state.restore(null);
        if (_disposed) return;
        state.changes.addListener(_middleChanged);
        _middleListeners.add(state.changes);
      }
    }
    await rightPanel.restore();
    // Disposed while the start was still reading: the application is gone.
    if (_disposed) return;
    rightPanel.activateArea(activeArea.id);
    _activeEditor.value = _frontEditorOf(activeArea.id);
    _restored = true;
    _writer.open();
    notifyListeners();
  }

  /// Every area's panels, panes and sizes back to the defaults, the right
  /// panel shown at its default width, and the stored layout removed — the
  /// next start lays the application out from the defaults too. The editors
  /// stay open, in each area's first pane, the one in front of the active
  /// pane still in front; the action bar keeps its order.
  void resetLayout() {
    for (final state in _states.values) {
      final front = state
          .panes[state.activePane.clamp(0, state.panes.length - 1)]
          .activeEditor;
      final editors = [for (final pane in state.panes) ...pane.editors];
      state
        ..leftTab = null
        ..leftWidth = ForgeDimensions.leftPanelDefaultWidth
        ..leftShown = true
        ..bottomTab = null
        ..bottomHeight = ForgeDimensions.bottomPanelDefaultHeight
        ..bottomShown = false
        ..maximized = null
        ..maximizeMode = null
        ..harmoniums.clear()
        ..panes.clear()
        ..panes.add(
          TomAreaPane()
            ..editors.addAll(editors)
            ..active = front == null ? 0 : editors.indexOf(front),
        )
        ..activePane = 0;
    }
    _rightWidth = ForgeDimensions.rightPanelDefaultWidth;
    _rightShown = true;
    _rightMaximized = null;
    _overlay = null;
    _pinnedTabs.clear();
    _pinnedHarmoniums.clear();
    _rightHarmoniums.clear();
    _unknownAreas.clear();
    _activeEditor.value = _frontEditorOf(activeArea.id);
    if (_restored) _writer.write(layoutKey, null);
    notifyListeners();
  }

  /// Completes when every change made so far is stored.
  Future<void> flushed() => _writer.flushed();

  /// The layout as it is written under [layoutKey].
  Map<String, Object?> toJson() => {
    'area': _activeAreaId,
    'areas': {
      ..._unknownAreas,
      for (final area in areas) area.id: _areaJson(area),
    },
    'pinned': {
      for (final entry in _pinnedTabs.entries) entry.key.name: entry.value,
    },
    'pinnedHarmoniums': {
      for (final entry in _pinnedHarmoniums.entries)
        entry.key: entry.value.toJson(),
    },
    'right': {
      'width': _round(_rightWidth),
      'shown': _rightShown,
      if (_rightHarmoniums.isNotEmpty)
        'harmoniums': {
          for (final entry in _rightHarmoniums.entries)
            entry.key: entry.value.toJson(),
        },
      if (_rightMaximized case final mode?) 'maximized': mode.name,
    },
  };

  Map<String, Object?> _areaJson(TomAreaRegistration area) {
    final state = _stateOf(area.id);
    final middle = area.middle;
    return {
      'left': {
        'tab': state.leftTab,
        'width': _round(state.leftWidth),
        'shown': state.leftShown,
      },
      'bottom': {
        'tab': state.bottomTab,
        'height': _round(state.bottomHeight),
        'shown': state.bottomShown,
      },
      'harmoniums': {
        for (final entry in state.harmoniums.entries)
          entry.key: entry.value.toJson(),
      },
      if ((state.maximized, state.maximizeMode) case (final part?, final mode?))
        'maximized': {'part': part.name, 'mode': mode.name},
      if (middle is TomAreaPanes) ...{
        'panes': [
          for (final pane in state.panes)
            {
              'weight': _round(pane.weight),
              'active': pane.active,
              'editors': [
                for (final e in pane.editors)
                  if (e.saveState() case final state?)
                    {'uri': e.uri.toString(), 'state': state}
                  else
                    e.uri.toString(),
              ],
            },
        ],
        'activePane': state.activePane,
      },
      if (middle is TomAreaCustomMiddle && middle.state != null)
        'middle': middle.state!.save(),
      if (area.state != null) 'state': area.state!.save(),
    };
  }

  void _readAreaBar(Object? stored) {
    if (stored is! Map) return;
    final order = stored['order'];
    if (order is List) {
      final known = {for (final area in areas) area.id};
      final stated = [
        for (final id in order)
          if (id is String && known.contains(id)) id,
      ];
      // A newly registered area the stored order does not name goes at its
      // registration place relative to those it does.
      _order = [
        ...stated,
        for (final id in _order)
          if (!stated.contains(id)) id,
      ];
    }
    final hidden = stored['hidden'];
    if (hidden is List) {
      _hidden
        ..clear()
        ..addAll([
          for (final id in hidden)
            if (id is String && _order.contains(id)) id,
        ]);
    }
  }

  Future<void> _readLayout(Object? stored) async {
    if (stored is! Map) {
      for (final area in areas) {
        await area.state?.restore(null);
        final middle = area.middle;
        if (middle is TomAreaCustomMiddle) await middle.state?.restore(null);
      }
      return;
    }
    final storedAreas = stored['areas'];
    final known = {for (final area in areas) area.id};
    if (storedAreas is Map) {
      for (final entry in storedAreas.entries) {
        if (entry.key is String && !known.contains(entry.key)) {
          _unknownAreas[entry.key as String] = entry.value;
        }
      }
    }
    for (final area in areas) {
      final json = storedAreas is Map ? storedAreas[area.id] : null;
      await _readArea(area, json is Map ? json : const {});
    }
    final active = stored['area'];
    if (active is String && known.contains(active)) _activeAreaId = active;
    final pinnedTabs = stored['pinned'];
    if (pinnedTabs is Map) {
      for (final kind in TomPinnedAreaKind.values) {
        final tab = pinnedTabs[kind.name];
        if (tab is String) _pinnedTabs[kind] = tab;
      }
    }
    final pinnedHarmoniums = stored['pinnedHarmoniums'];
    if (pinnedHarmoniums is Map) {
      for (final entry in pinnedHarmoniums.entries) {
        final layout = TomHarmoniumLayout.fromJson(entry.value);
        if (entry.key is String && layout != null) {
          _pinnedHarmoniums[entry.key as String] = layout;
        }
      }
    }
    final right = stored['right'];
    if (right is Map) {
      final width = right['width'];
      if (width is num) {
        _rightWidth = width.toDouble().clamp(minSideWidth, maxSideWidth);
      }
      if (right['shown'] is bool) _rightShown = right['shown'] as bool;
      final harmoniums = right['harmoniums'];
      if (harmoniums is Map) {
        for (final entry in harmoniums.entries) {
          final layout = TomHarmoniumLayout.fromJson(entry.value);
          if (entry.key is String && layout != null) {
            _rightHarmoniums[entry.key as String] = layout;
          }
        }
      }
      _rightMaximized = TomAreaMaximizeMode.values
          .where((m) => m.name == right['maximized'])
          .firstOrNull;
    }
  }

  Future<void> _readArea(TomAreaRegistration area, Map json) async {
    final state = _stateOf(area.id);
    final left = json['left'];
    if (left is Map) {
      if (left['tab'] is String) state.leftTab = left['tab'] as String;
      final width = left['width'];
      if (width is num) {
        state.leftWidth = width.toDouble().clamp(minSideWidth, maxSideWidth);
      }
      if (left['shown'] is bool) state.leftShown = left['shown'] as bool;
    }
    final bottom = json['bottom'];
    if (bottom is Map) {
      if (bottom['tab'] is String) state.bottomTab = bottom['tab'] as String;
      final height = bottom['height'];
      if (height is num && height >= minBottomHeight) {
        state.bottomHeight = height.toDouble();
      }
      if (bottom['shown'] is bool) state.bottomShown = bottom['shown'] as bool;
    }
    final harmoniums = json['harmoniums'];
    if (harmoniums is Map) {
      for (final entry in harmoniums.entries) {
        final layout = TomHarmoniumLayout.fromJson(entry.value);
        if (entry.key is String && layout != null) {
          state.harmoniums[entry.key as String] = layout;
        }
      }
    }
    final maximized = json['maximized'];
    if (maximized is Map) {
      final part = TomAreaMaximizable.values
          .where((p) => p.name == maximized['part'])
          .firstOrNull;
      final mode = TomAreaMaximizeMode.values
          .where((m) => m.name == maximized['mode'])
          .firstOrNull;
      if (part != null &&
          part != TomAreaMaximizable.rightPanel &&
          mode != null) {
        state
          ..maximized = part
          ..maximizeMode = mode;
      }
    }
    // The area's own state first: the panes' editors may need it (the
    // documents they show open).
    await area.state?.restore(json['state']);
    final middle = area.middle;
    switch (middle) {
      case TomAreaPanes():
        await _readPanes(area.id, json['panes'], json['activePane']);
      case TomAreaCustomMiddle(:final state?):
        await state.restore(json['middle']);
      case TomAreaCustomMiddle():
        break;
    }
  }

  Future<void> _readPanes(String areaId, Object? panes, Object? active) async {
    if (panes is! List || panes.isEmpty) return;
    final state = _stateOf(areaId);
    // What the user opened while the start was still reading stays where it
    // is; the remembered panes come after it.
    final opened = state.panes.any((p) => p.editors.isNotEmpty);
    final restored = <TomAreaPane>[];
    for (final json in panes.take(maxPanes)) {
      if (json is! Map) continue;
      final weight = json['weight'];
      final pane = TomAreaPane(
        weight: weight is num && weight > 0 ? weight.toDouble() : 1,
      );
      final uris = json['editors'];
      if (uris is List) {
        for (final entry in uris) {
          // An editor is its URI, or its URI with the state it saved.
          final (text, saved) = switch (entry) {
            final String uri => (uri, null),
            {'uri': final String uri, 'state': final Map state} => (
              uri,
              state.cast<String, dynamic>(),
            ),
            _ => (null, null),
          };
          final uri = text == null ? null : Uri.tryParse(text);
          if (uri == null) continue;
          final editor = await editorFor?.call(uri);
          if (editor == null) continue;
          if (saved != null) editor.restoreState(saved);
          pane.editors.add(editor);
        }
      }
      final front = json['active'];
      pane.active = front is int && front < pane.editors.length && front >= 0
          ? front
          : 0;
      restored.add(pane);
    }
    if (restored.isEmpty) return;
    if (opened) {
      for (final pane in restored) {
        if (state.panes.length >= maxPanes) {
          state.panes.last.editors.addAll(pane.editors);
        } else if (pane.editors.isNotEmpty) {
          state.panes.add(pane);
        }
      }
      return;
    }
    state.panes
      ..clear()
      ..addAll(restored);
    state.activePane = active is int && active >= 0 && active < restored.length
        ? active
        : 0;
  }

  void _middleChanged() => _changed();

  void _changed() {
    if (_restored) _writer.write(layoutKey, toJson());
    notifyListeners();
  }

  void _areaBarChanged() {
    if (_restored) {
      _writer.write(areaBarKey, {
        'order': _order,
        'hidden': [
          for (final id in _order)
            if (_hidden.contains(id)) id,
        ],
      });
    }
    notifyListeners();
  }

  _AreaState _stateOf(String areaId) =>
      _states[areaId] ??
      (throw ArgumentError.value(areaId, 'areaId', 'not a registered area'));

  static double _round(double value) => double.parse(value.toStringAsFixed(2));

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    for (final (editor, listener) in _middleEditors) {
      editor.removeListener(listener);
    }
    for (final listenable in _middleListeners) {
      listenable.removeListener(_middleChanged);
    }
    rightPanel
      ..removeListener(notifyListeners)
      ..dispose();
    for (final node in regionNodes.values) {
      node.dispose();
    }
    _activeEditor.dispose();
    super.dispose();
  }
}

/// The store [TomAreaLayoutController.restore] is given, behind the one the
/// right panel's model holds from the start: nothing is read or written
/// before the restore names it.
class _LateStateStore implements ForgeStateStore {
  ForgeStateStore? target;

  @override
  Future<Object?> read(String key) async => target?.read(key);

  @override
  Future<void> write(String key, Object? document) async =>
      target?.write(key, document);

  @override
  Future<List<String>> keys({String prefix = ''}) async =>
      await target?.keys(prefix: prefix) ?? const [];

  @override
  Future<void> flushed() async => target?.flushed();
}
