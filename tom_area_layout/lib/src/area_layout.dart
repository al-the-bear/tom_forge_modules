import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';

import 'area_layout_controller.dart';
import 'area_layout_texts.dart';
import 'area_registration.dart';
import 'harmonium.dart';
import 'separator.dart';

/// One of the layout's own actions: the panel toggles and split right. An
/// application lists them in its command search and binds their keys; the
/// layout shows the panel toggles at the end of the icon bar.
@immutable
class TomAreaFrameAction {
  const TomAreaFrameAction({
    required this.id,
    required this.title,
    required this.icon,
    required this.run,
  });

  /// The element id under the layout's scope (`actions.<name>Action`).
  final String id;

  /// The action's title, read at the root under the layout's scope.
  final ForgeText title;

  final IconData icon;

  /// Runs it on [controller].
  final void Function(TomAreaLayoutController controller) run;

  /// How the user may use it now (`textScope.auth(id)`).
  TomAuthState get grade => TomAreaLayoutTexts.textScope.auth(id);
}

/// The layout's own actions.
abstract final class TomAreaFrameActions {
  static final toggleLeftPanel = TomAreaFrameAction(
    id: 'actions.toggleLeftPanelAction',
    title: const TomAreaLayoutText('actions.toggleLeftPanelAction.label'),
    icon: Icons.vertical_split_outlined,
    run: (c) => c.toggleLeftPanel(),
  );

  static final toggleBottomPanel = TomAreaFrameAction(
    id: 'actions.toggleBottomPanelAction',
    title: const TomAreaLayoutText('actions.toggleBottomPanelAction.label'),
    icon: Icons.call_to_action_outlined,
    run: (c) => c.toggleBottomPanel(),
  );

  static final toggleRightPanel = TomAreaFrameAction(
    id: 'actions.toggleRightPanelAction',
    title: const TomAreaLayoutText('actions.toggleRightPanelAction.label'),
    icon: Icons.view_sidebar_outlined,
    run: (c) => c.toggleRightPanel(),
  );

  static final splitRight = TomAreaFrameAction(
    id: 'actions.splitRightAction',
    title: const TomAreaLayoutText('actions.splitRightAction.label'),
    icon: Icons.vertical_split,
    run: (c) =>
        c.splitRight(editor: c.activePaneOf(c.activeArea.id)?.activeEditor),
  );

  /// Every one of them.
  static List<TomAreaFrameAction> get all => [
    toggleLeftPanel,
    toggleBottomPanel,
    toggleRightPanel,
    splitRight,
  ];
}

/// The area layout: a full-screen application of areas (D4 §2).
///
/// Top to bottom: the icon bar across the window ([iconBar], or [iconBarGroups]
/// drawn by `tom_forge_shared_ui`'s [ForgeActionBar]) with the panel toggles
/// at its end; below it the action bar at the far left (one entry per
/// registered area, configuration and account pinned at its bottom), the
/// left panel, the middle panel with the bottom panel under it, and the
/// right panel; the status line across the bottom ([statusBar], or
/// [statusItems] drawn by [ForgeStatusBar]).
///
/// Every area keeps its panels while another is shown: their widgets stay
/// built (offstage), so a tree's scroll position or a field's text survives
/// a switch. Separators drag the left, right and bottom panels' sizes and
/// the panes' proportions; the left and right panels are drawn at most half
/// the window, the bottom panel at most half its height, and the middle
/// panel never below [ForgeDimensions.middlePanelMinWidth].
class TomAreaLayout extends StatelessWidget {
  const TomAreaLayout({
    super.key,
    required this.controller,
    this.api,
    this.iconBar,
    this.iconBarGroups,
    this.statusBar,
    this.statusItems,
    this.statusRebuild,
  }) : assert(
         iconBar == null || iconBarGroups == null,
         'give the icon bar as a widget or as groups, not both',
       ),
       assert(
         statusBar == null || statusItems == null,
         'give the status line as a widget or as items, not both',
       );

  final TomAreaLayoutController controller;

  /// The application's kit: each editor in a pane is shown through a
  /// [ForgeEditorSurface] of it (reported open and active to its state, its
  /// keys routed, Find). Null: an editor's own view, connected to nothing.
  final ForgeKitApi? api;

  /// The icon bar's content, left of the panel toggles; none: only the
  /// toggles.
  final Widget? iconBar;

  /// The icon bar's groups, drawn by [ForgeActionBar] (asked on every
  /// build). A window too narrow for them all scrolls the bar sideways
  /// rather than dropping a group (`ForgeActionBar.scrolls`).
  final List<ForgeActionGroup> Function(BuildContext context)? iconBarGroups;

  /// The status line; none and no [statusItems]: no status line.
  final Widget? statusBar;

  /// The status line's items, drawn by [ForgeStatusBar] (asked on every
  /// build); [statusRebuild] notifies when they must be asked again.
  final List<ForgeStatusItem> Function(BuildContext context)? statusItems;
  final Listenable? statusRebuild;

  /// The keys of the layout's parts, for applications and tests.
  static Key areaEntryKey(String areaId) => ValueKey('tom.area.entry.$areaId');
  static Key pinnedEntryKey(TomPinnedAreaKind kind) =>
      ValueKey('tom.area.pinned.${kind.name}');
  static Key badgeKey(String areaId) => ValueKey('tom.area.badge.$areaId');
  static const Key leftPanelKey = ValueKey('tom.area.panel.left');
  static const Key bottomPanelKey = ValueKey('tom.area.panel.bottom');
  static const Key rightPanelKey = ValueKey('tom.area.panel.right');
  static const Key middlePanelKey = ValueKey('tom.area.panel.middle');
  static const Key leftSeparatorKey = ValueKey('tom.area.separator.left');
  static const Key bottomSeparatorKey = ValueKey('tom.area.separator.bottom');
  static const Key rightSeparatorKey = ValueKey('tom.area.separator.right');
  static Key leftTabKey(String tabId) => ValueKey('tom.area.leftTab.$tabId');
  static Key bottomTabKey(String tabId) =>
      ValueKey('tom.area.bottomTab.$tabId');
  static Key paneKey(int index) => ValueKey('tom.area.pane.$index');
  static Key paneBodyKey(int index) => ValueKey('tom.area.pane.body.$index');
  static Key paneEdgeKey(int index, bool left) =>
      ValueKey('tom.area.pane.edge.${left ? 'left' : 'right'}.$index');
  static const Key emptyPanesKey = ValueKey('tom.area.panes.empty');
  static Key paneSeparatorKey(int index) =>
      ValueKey('tom.area.pane.separator.$index');
  static Key editorTabKey(ForgeEditor editor) =>
      ValueKey('tom.area.editorTab.${editor.uri}');
  static Key closeTabKey(ForgeEditor editor) =>
      ValueKey('tom.area.closeTab.${editor.uri}');
  static Key frameActionKey(String actionId) =>
      ValueKey('tom.area.frameAction.$actionId');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final texts = TomAreaLayoutTexts.textScope;
      final groups = iconBarGroups?.call(context);
      final items = statusItems?.call(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: ForgeDimensions.tabBarHeight + 4,
            child: Row(
              children: [
                Expanded(
                  child:
                      iconBar ??
                      (groups == null
                          ? const SizedBox.shrink()
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: ForgeActionBar(
                                groups: groups,
                                scrolls: true,
                              ),
                            )),
                ),
                _PanelToggles(controller: controller),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (texts.auth('areas.areaListView').isVisible) ...[
                    _AreaBar(controller: controller),
                    const VerticalDivider(width: 1),
                  ],
                  Expanded(
                    child: _Panels(
                      controller: controller,
                      api: api,
                      width: constraints.maxWidth,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (statusBar != null || items != null) ...[
            const Divider(height: 1),
            statusBar ?? ForgeStatusBar(items: items!, rebuild: statusRebuild),
          ],
        ],
      );
    },
  );
}

/// The panel toggles at the end of the icon bar.
class _PanelToggles extends StatelessWidget {
  const _PanelToggles({required this.controller});

  final TomAreaLayoutController controller;

  @override
  Widget build(BuildContext context) {
    final shown = {
      TomAreaFrameActions.toggleLeftPanel.id: controller.isLeftShown,
      TomAreaFrameActions.toggleBottomPanel.id: controller.isBottomShown,
      TomAreaFrameActions.toggleRightPanel.id: controller.isRightShown,
    };
    final resolver = TomAreaLayoutTexts.textScope;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final action in [
          TomAreaFrameActions.toggleLeftPanel,
          TomAreaFrameActions.toggleBottomPanel,
          TomAreaFrameActions.toggleRightPanel,
        ])
          if (action.grade.isVisible)
            ForgeNotPermitted.grade(
              grade: action.grade,
              child: IconButton(
                key: TomAreaLayout.frameActionKey(action.id),
                tooltip: resolver.resolve(action.title),
                isSelected: shown[action.id],
                iconSize: ForgeDimensions.iconToolbar,
                icon: Icon(action.icon),
                onPressed: action.grade.isInteractive
                    ? () => action.run(controller)
                    : null,
              ),
            ),
      ],
    );
  }
}

/// The action bar: one entry per offered area, configuration and account
/// pinned at its bottom; a context menu hides an entry and shows hidden ones,
/// dragging an entry reorders the bar.
class _AreaBar extends StatelessWidget {
  const _AreaBar({required this.controller});

  final TomAreaLayoutController controller;

  static const double extent = 48;

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final areas = controller.visibleAreas;
    final shownArea = controller.pinnedShown == null
        ? controller.activeArea.id
        : null;
    return Semantics(
      label: texts.text('areas.areaListView.title'),
      container: true,
      child: Container(
        width: extent,
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < areas.length; i++)
                    _AreaEntry(
                      controller: controller,
                      area: areas[i],
                      index: i,
                      selected:
                          areas[i].id == shownArea && controller.isLeftShown,
                    ),
                ],
              ),
            ),
            for (final kind in TomPinnedAreaKind.values)
              if (controller.pinned(kind) case final pinned?)
                _PinnedEntry(controller: controller, kind: kind, area: pinned),
          ],
        ),
      ),
    );
  }
}

class _AreaEntry extends StatelessWidget {
  const _AreaEntry({
    required this.controller,
    required this.area,
    required this.index,
    required this.selected,
  });

  final TomAreaLayoutController controller;
  final TomAreaRegistration area;
  final int index;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(
      context,
      area.grade?.call() ?? TomAuthState.full,
    );
    final title = area.title();
    Widget button = IconButton(
      key: TomAreaLayout.areaEntryKey(area.id),
      tooltip: title,
      isSelected: selected,
      icon: Icon(area.icon),
      onPressed: grade.isInteractive
          ? () => controller.selectArea(area.id)
          : null,
    );
    if (area.badge case final badge?) {
      button = ValueListenableBuilder<int>(
        valueListenable: badge,
        builder: (context, count, child) => Badge(
          key: TomAreaLayout.badgeKey(area.id),
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: child,
        ),
        child: button,
      );
    }
    button = ForgeNotPermitted.grade(grade: grade, child: button);
    final entry = SizedBox(
      width: _AreaBar.extent,
      height: _AreaBar.extent,
      child: Center(child: button),
    );
    return DragTarget<_AreaDrag>(
      onWillAcceptWithDetails: (details) => details.data.areaId != area.id,
      onAcceptWithDetails: (details) =>
          controller.moveArea(details.data.areaId, _orderIndexOf(area.id)),
      builder: (context, candidates, _) => GestureDetector(
        onSecondaryTapUp: (details) =>
            _showMenu(context, details.globalPosition),
        onLongPressStart: (details) =>
            _showMenu(context, details.globalPosition),
        child: Draggable<_AreaDrag>(
          data: _AreaDrag(area.id),
          axis: Axis.vertical,
          feedback: Material(
            elevation: 4,
            child: SizedBox(
              width: _AreaBar.extent,
              height: _AreaBar.extent,
              child: Icon(area.icon),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: entry),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: candidates.isEmpty
                  ? null
                  : Border(
                      top: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
            ),
            child: entry,
          ),
        ),
      ),
    );
  }

  int _orderIndexOf(String id) => controller.areaOrder.indexOf(id);

  Future<void> _showMenu(BuildContext context, Offset position) async {
    final texts = TomAreaLayoutTexts.textScope;
    final hideGrade = texts.auth('actions.hideAreaAction');
    final showGrade = texts.auth('actions.showAreaAction');
    final hidden = controller.hiddenOfferedAreas;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        if (hideGrade.isVisible)
          PopupMenuItem(
            value: '',
            enabled: hideGrade.isInteractive,
            child: Text(
              texts.text(
                'actions.hideAreaAction.label',
                params: {'area': area.title()},
              ),
            ),
          ),
        if (showGrade.isVisible)
          for (final other in hidden)
            PopupMenuItem(
              value: other.id,
              enabled: showGrade.isInteractive,
              child: Text(
                texts.text(
                  'actions.showAreaAction.label',
                  params: {'area': other.title()},
                ),
              ),
            ),
      ],
    );
    if (choice == null) return;
    if (choice.isEmpty) {
      controller.hideArea(area.id);
    } else {
      controller.showArea(choice);
    }
  }
}

/// What dragging an action-bar entry carries.
@immutable
class _AreaDrag {
  const _AreaDrag(this.areaId);
  final String areaId;
}

class _PinnedEntry extends StatelessWidget {
  const _PinnedEntry({
    required this.controller,
    required this.kind,
    required this.area,
  });

  final TomAreaLayoutController controller;
  final TomPinnedAreaKind kind;
  final TomPinnedArea area;

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final (grade, title, icon) = switch (kind) {
      TomPinnedAreaKind.configuration => (
        texts.auth('areas.configurationTab'),
        texts.text('areas.configurationTab.text'),
        Icons.settings_outlined,
      ),
      TomPinnedAreaKind.account => (
        texts.auth('areas.accountTab'),
        texts.text('areas.accountTab.text'),
        Icons.account_circle_outlined,
      ),
    };
    final narrowed = grade.narrow(area.grade?.call() ?? TomAuthState.full);
    if (!narrowed.isVisible) return const SizedBox.shrink();
    return SizedBox(
      width: _AreaBar.extent,
      height: _AreaBar.extent,
      child: Center(
        child: ForgeNotPermitted.grade(
          grade: narrowed,
          child: IconButton(
            key: TomAreaLayout.pinnedEntryKey(kind),
            tooltip: title,
            isSelected: controller.pinnedShown == kind,
            icon: Icon(icon),
            onPressed: narrowed.isInteractive
                ? () => controller.showPinned(kind)
                : null,
          ),
        ),
      ),
    );
  }
}

/// The left, middle, bottom and right panels with their separators.
class _Panels extends StatelessWidget {
  const _Panels({
    required this.controller,
    required this.api,
    required this.width,
  });

  final TomAreaLayoutController controller;
  final ForgeKitApi? api;

  /// The width the panels share.
  final double width;

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final half = width / 2;
    final leftOwnerHasTabs = controller.leftTabs.isNotEmpty;
    final showLeft =
        controller.isLeftShown &&
        leftOwnerHasTabs &&
        texts.auth('panels.leftPanel').isVisible;
    final showRight =
        controller.isRightShown &&
        controller.rightPanel.tabs.isNotEmpty &&
        texts.auth('panels.rightPanel').isVisible;
    // Each side panel at most half the window, and together never leaving
    // the middle panel less than its minimum.
    var leftWidth = showLeft ? math.min(controller.leftWidth, half) : 0.0;
    var rightWidth = showRight ? math.min(controller.rightWidth, half) : 0.0;
    final separators =
        (showLeft ? ForgeDimensions.dividerHitTarget : 0) +
        (showRight ? ForgeDimensions.dividerHitTarget : 0);
    final room = width - separators - ForgeDimensions.middlePanelMinWidth;
    if (leftWidth + rightWidth > room && leftWidth + rightWidth > 0) {
      final scale = math.max(room, 0) / (leftWidth + rightWidth);
      leftWidth *= scale;
      rightWidth *= scale;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Offstage rather than absent, so every area's left panel keeps its
        // state while hidden.
        Offstage(
          offstage: !showLeft,
          child: SizedBox(
            key: TomAreaLayout.leftPanelKey,
            width: showLeft ? leftWidth : 0,
            child: _LeftPanels(controller: controller),
          ),
        ),
        if (showLeft)
          TomAreaSeparator(
            key: TomAreaLayout.leftSeparatorKey,
            direction: Axis.vertical,
            onDrag: (dx) => controller.leftWidth = leftWidth + dx,
          ),
        Expanded(
          child: _MiddleAndBottom(controller: controller, api: api),
        ),
        if (showRight) ...[
          TomAreaSeparator(
            key: TomAreaLayout.rightSeparatorKey,
            direction: Axis.vertical,
            onDrag: (dx) => controller.rightWidth = rightWidth - dx,
          ),
          SizedBox(
            key: TomAreaLayout.rightPanelKey,
            width: rightWidth,
            child: Semantics(
              label: texts.text('panels.rightPanel.title'),
              container: true,
              child: ForgeGraded(
                grade: texts.auth('panels.rightPanel'),
                child: ForgeRightPanel(model: controller.rightPanel),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Every area's and pinned entry's left panel, the one on show in front.
class _LeftPanels extends StatelessWidget {
  const _LeftPanels({required this.controller});

  final TomAreaLayoutController controller;

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final areas = [
      for (final area in controller.areas)
        if (controller.isOffered(area)) area,
    ];
    final pinned = [
      for (final kind in TomPinnedAreaKind.values)
        if (controller.pinned(kind) != null) kind,
    ];
    final shown = switch (controller.pinnedShown) {
      final kind? => areas.length + pinned.indexOf(kind),
      null => areas.indexWhere((a) => a.id == controller.activeArea.id),
    };
    return Semantics(
      label: texts.text('panels.leftPanel.title'),
      container: true,
      child: ForgeGraded(
        grade: texts.auth('panels.leftPanel'),
        child: IndexedStack(
          index: math.max(shown, 0),
          sizing: StackFit.expand,
          children: [
            for (final area in areas)
              KeyedSubtree(
                key: ValueKey('tom.area.left.${area.id}'),
                child: ForgeAuthGrade(
                  grade: area.grade?.call() ?? TomAuthState.full,
                  child: _TabbedPanel(
                    controller: controller,
                    panel: TomAreaPanel.left,
                    tabs: [
                      for (final tab in area.leftTabs)
                        if (tab.isAvailable) tab,
                    ],
                    frontTabId: controller.leftTabIdOfArea(area.id),
                    areaId: area.id,
                    onSelect: (tabId) {
                      if (controller.activeArea.id == area.id) {
                        controller.selectLeftTab(tabId);
                      }
                    },
                  ),
                ),
              ),
            for (final kind in pinned)
              KeyedSubtree(
                key: ValueKey('tom.area.left.pinned.${kind.name}'),
                child: ForgeAuthGrade(
                  grade:
                      controller.pinned(kind)!.grade?.call() ??
                      TomAuthState.full,
                  child: _TabbedPanel(
                    controller: controller,
                    panel: TomAreaPanel.left,
                    tabs: [
                      for (final tab in controller.pinned(kind)!.tabs)
                        if (tab.isAvailable) tab,
                    ],
                    frontTabId: controller.leftTabIdOfPinned(kind),
                    pinnedKind: kind,
                    onSelect: (tabId) {
                      if (controller.pinnedShown == kind) {
                        controller.selectLeftTab(tabId);
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A panel of tabs: a tab row (when there is more than one tab) above the
/// tab in front; every tab's view stays built, so it keeps its state while
/// another is in front. A harmonium tab draws its sections.
class _TabbedPanel extends StatelessWidget {
  const _TabbedPanel({
    required this.controller,
    required this.panel,
    required this.tabs,
    required this.frontTabId,
    required this.onSelect,
    this.areaId,
    this.pinnedKind,
  });

  final TomAreaLayoutController controller;
  final TomAreaPanel panel;
  final List<TomAreaTab> tabs;
  final String? frontTabId;
  final ValueChanged<String> onSelect;
  final String? areaId;
  final TomPinnedAreaKind? pinnedKind;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) return const SizedBox.shrink();
    final front = math.max(tabs.indexWhere((t) => t.id == frontTabId), 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tabs.length > 1 || panel == TomAreaPanel.bottom) ...[
          SizedBox(
            height: ForgeDimensions.tabBarHeight,
            child: panel == TomAreaPanel.bottom
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final tab in tabs)
                          if (ForgeAuthGrade.narrow(
                            context,
                            tab.grade?.call() ?? TomAuthState.full,
                          ).isVisible)
                            _PanelTabButton(
                              key: TomAreaLayout.bottomTabKey(tab.id),
                              tab: tab,
                              selected: tab.id == tabs[front].id,
                              onTap: () => onSelect(tab.id),
                            ),
                      ],
                    ),
                  )
                : _IconTabStrip(
                    tabs: tabs,
                    front: tabs[front],
                    onSelect: onSelect,
                  ),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: IndexedStack(
            index: front,
            sizing: StackFit.expand,
            children: [
              for (final tab in tabs)
                KeyedSubtree(
                  key: ValueKey('tom.area.${panel.name}.body.${tab.id}'),
                  child: ForgeGraded(
                    grade: tab.grade?.call() ?? TomAuthState.full,
                    child: tab.builder != null
                        ? Builder(builder: tab.builder!)
                        : TomHarmonium(
                            axis: panel == TomAreaPanel.bottom
                                ? Axis.horizontal
                                : Axis.vertical,
                            sections: tab.sections,
                            layout: controller.harmonium(
                              panel,
                              tab,
                              areaId: areaId,
                              pinnedKind: pinnedKind,
                            ),
                            onChanged: (layout) => controller.setHarmonium(
                              panel,
                              tab,
                              layout,
                              areaId: areaId,
                              pinnedKind: pinnedKind,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A side panel's tab strip: every tab an icon button (its title the
/// tooltip), so all of them fit and stay reachable however many an area
/// has, followed by the front tab's title.
class _IconTabStrip extends StatelessWidget {
  const _IconTabStrip({
    required this.tabs,
    required this.front,
    required this.onSelect,
  });

  final List<TomAreaTab> tabs;
  final TomAreaTab front;
  final ValueChanged<String> onSelect;

  /// The narrowest the front tab's title is drawn; with less room the strip
  /// shows the icons alone.
  static const double minTitleWidth = 60;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final icons = tabs.length * ForgeDimensions.tabBarHeight;
        final showTitle = constraints.maxWidth - icons - 6 >= minTitleWidth;
        final strip = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tab in tabs)
              if (ForgeAuthGrade.narrow(
                context,
                tab.grade?.call() ?? TomAuthState.full,
              ).isVisible)
                _IconTab(
                  key: TomAreaLayout.leftTabKey(tab.id),
                  tab: tab,
                  selected: tab.id == front.id,
                  onTap: () => onSelect(tab.id),
                ),
          ],
        );
        return Row(
          children: [
            // With the title shown every icon has its room; without it, a
            // strip wider than the panel scrolls.
            if (showTitle)
              strip
            else
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: strip,
                ),
              ),
            if (showTitle) ...[
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  front.title(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _IconTab extends StatelessWidget {
  const _IconTab({
    super.key,
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final TomAreaTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(
      context,
      tab.grade?.call() ?? TomAuthState.full,
    );
    if (!grade.isVisible) return const SizedBox.shrink();
    return ForgeNotPermitted.grade(
      grade: grade,
      child: IconButton(
        tooltip: tab.title(),
        isSelected: selected,
        iconSize: ForgeDimensions.iconToolbar,
        constraints: const BoxConstraints.tightFor(
          width: ForgeDimensions.tabBarHeight,
          height: ForgeDimensions.tabBarHeight,
        ),
        padding: EdgeInsets.zero,
        icon: Icon(tab.icon),
        onPressed: onTap,
      ),
    );
  }
}

class _PanelTabButton extends StatelessWidget {
  const _PanelTabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final TomAreaTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(
      context,
      tab.grade?.call() ?? TomAuthState.full,
    );
    if (!grade.isVisible) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final title = tab.title();
    return ForgeNotPermitted.grade(
      grade: grade,
      child: Tooltip(
        message: title,
        child: InkWell(
          onTap: grade.isVisible ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(tab.icon, size: ForgeDimensions.iconToolbar),
                const SizedBox(width: 6),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: selected ? theme.colorScheme.primary : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The middle panel with the bottom panel below it, for every area (the one
/// on show in front).
class _MiddleAndBottom extends StatelessWidget {
  const _MiddleAndBottom({required this.controller, required this.api});

  final TomAreaLayoutController controller;
  final ForgeKitApi? api;

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final areas = [
      for (final area in controller.areas)
        if (controller.isOffered(area)) area,
    ];
    final shown = areas.indexWhere((a) => a.id == controller.activeArea.id);
    final bottomGrade = texts.auth('panels.bottomPanel');
    return LayoutBuilder(
      builder: (context, constraints) {
        final showBottom =
            controller.isBottomShown &&
            controller.bottomTabs.isNotEmpty &&
            bottomGrade.isVisible;
        final bottomHeight = showBottom
            ? math.min(controller.bottomHeight, constraints.maxHeight / 2)
            : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: IndexedStack(
                key: TomAreaLayout.middlePanelKey,
                index: math.max(shown, 0),
                sizing: StackFit.expand,
                children: [
                  for (final area in areas)
                    KeyedSubtree(
                      key: ValueKey('tom.area.middle.${area.id}'),
                      child: ForgeAuthGrade(
                        grade: area.grade?.call() ?? TomAuthState.full,
                        child: switch (area.middle) {
                          TomAreaCustomMiddle(:final builder) => Builder(
                            builder: builder,
                          ),
                          TomAreaPanes(
                            :final emptyState,
                            :final drops,
                            :final below,
                          ) =>
                            LayoutBuilder(
                              builder: (context, constraints) => Column(
                                children: [
                                  Expanded(
                                    child: _PanesView(
                                      controller: controller,
                                      api: api,
                                      drops: drops,
                                      areaId: area.id,
                                      emptyState: emptyState,
                                    ),
                                  ),
                                  ?below?.call(context, constraints.maxHeight),
                                ],
                              ),
                            ),
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (showBottom)
              TomAreaSeparator(
                key: TomAreaLayout.bottomSeparatorKey,
                direction: Axis.horizontal,
                onDrag: (dy) => controller.bottomHeight = bottomHeight - dy,
              ),
            Offstage(
              offstage: !showBottom,
              child: SizedBox(
                key: TomAreaLayout.bottomPanelKey,
                height: bottomHeight,
                child: Semantics(
                  label: texts.text('panels.bottomPanel.title'),
                  container: true,
                  child: ForgeGraded(
                    grade: bottomGrade,
                    child: IndexedStack(
                      index: math.max(shown, 0),
                      sizing: StackFit.expand,
                      children: [
                        for (final area in areas)
                          KeyedSubtree(
                            key: ValueKey('tom.area.bottom.${area.id}'),
                            child: ForgeAuthGrade(
                              grade: area.grade?.call() ?? TomAuthState.full,
                              child: _TabbedPanel(
                                controller: controller,
                                panel: TomAreaPanel.bottom,
                                tabs: [
                                  for (final tab in area.bottomTabs)
                                    if (tab.isAvailable) tab,
                                ],
                                frontTabId: controller.bottomTabIdOfArea(
                                  area.id,
                                ),
                                areaId: area.id,
                                onSelect: (tabId) {
                                  if (controller.activeArea.id == area.id) {
                                    controller.selectBottomTab(tabId);
                                  }
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Whether a pane takes [data]: a tab of a kit editor, or what the area's
/// [drops] accept.
bool _accepts(TomAreaDropHandler? drops, Object? data) =>
    data is _EditorDrag || (data != null && (drops?.accepts(data) ?? false));

/// A drop of [data] at [at]: a kit editor's tab moves there (a new pane on
/// an edge), anything else goes to the area's [drops].
void _dropped(
  TomAreaLayoutController controller,
  TomAreaDropHandler? drops,
  Object data,
  TomAreaPaneDrop at,
) {
  if (data is _EditorDrag) {
    final edge = at.edge;
    if (edge == null) {
      controller.moveEditor(
        data.editor,
        areaId: at.areaId,
        paneIndex: at.paneIndex,
      );
    } else {
      controller.split(
        at.paneIndex,
        areaId: at.areaId,
        editor: data.editor,
        before: edge == TomAreaPaneEdge.left,
      );
    }
    return;
  }
  drops?.drop(data, at);
}

/// What dragging a pane's tab carries.
@immutable
class _EditorDrag {
  const _EditorDrag(this.editor);
  final ForgeEditor editor;
}

/// An area's 1–4 panes side by side, each a tab row of kit editors above the
/// one in front, with draggable separators between them (D4 §2.2).
class _PanesView extends StatelessWidget {
  const _PanesView({
    required this.controller,
    required this.api,
    required this.areaId,
    required this.emptyState,
    required this.drops,
  });

  final TomAreaLayoutController controller;
  final ForgeKitApi? api;
  final String areaId;
  final WidgetBuilder? emptyState;
  final TomAreaDropHandler? drops;

  @override
  Widget build(BuildContext context) {
    final panes = controller.panesOf(areaId);
    if (panes.every((p) => p.editors.isEmpty)) {
      return DragTarget<Object>(
        key: TomAreaLayout.emptyPanesKey,
        onWillAcceptWithDetails: (details) => _accepts(drops, details.data),
        onAcceptWithDetails: (details) => _dropped(
          controller,
          drops,
          details.data,
          TomAreaPaneDrop(areaId: areaId, paneIndex: 0),
        ),
        builder: (context, _, _) =>
            emptyState?.call(context) ?? const _EmptyPanes(),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth -
            ForgeDimensions.dividerHitTarget * (panes.length - 1);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < panes.length; i++) ...[
              if (i > 0)
                TomAreaSeparator(
                  key: TomAreaLayout.paneSeparatorKey(i),
                  direction: Axis.vertical,
                  onDrag: (dx) => controller.resizePanes(i, dx, width),
                ),
              Expanded(
                flex: (panes[i].weight * 1000).round().clamp(1, 1 << 30),
                child: _Pane(
                  key: TomAreaLayout.paneKey(i),
                  controller: controller,
                  api: api,
                  drops: drops,
                  areaId: areaId,
                  index: i,
                  pane: panes[i],
                  active: controller.activePaneIndexOf(areaId) == i,
                  canSplit: panes.length < TomAreaLayoutController.maxPanes,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A pane's tab row: [ForgeDimensions.tabBarHeight], taller when the
/// reader's text scale makes a tab's title taller than the row leaves room
/// for.
double _tabRowHeight(BuildContext context) {
  final style = Theme.of(context).textTheme.labelLarge;
  final size = style?.fontSize ?? 14;
  final line =
      MediaQuery.textScalerOf(context).scale(size) * (style?.height ?? 1.43);
  // The room around the title at scale 1, kept at every scale.
  final around = ForgeDimensions.tabBarHeight - size * (style?.height ?? 1.43);
  return math.max(ForgeDimensions.tabBarHeight, line + around);
}

class _EmptyPanes extends StatelessWidget {
  const _EmptyPanes();

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      TomAreaLayoutTexts.textScope.text('panes.emptyText.label'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(fontStyle: FontStyle.italic),
    ),
  );
}

class _Pane extends StatelessWidget {
  const _Pane({
    super.key,
    required this.controller,
    required this.api,
    required this.drops,
    required this.areaId,
    required this.index,
    required this.pane,
    required this.active,
    required this.canSplit,
  });

  final TomAreaLayoutController controller;
  final ForgeKitApi? api;
  final TomAreaDropHandler? drops;
  final String areaId;
  final int index;
  final TomAreaPane pane;
  final bool active;
  final bool canSplit;

  /// A pane edge's drop band: at most 48 lp, never more than a fifth of the
  /// pane (D4 §2.2).
  static double edgeBand(double width) => math.min(48, width / 5);

  @override
  Widget build(BuildContext context) {
    final texts = TomAreaLayoutTexts.textScope;
    final split = TomAreaFrameActions.splitRight;
    final front = pane.activeEditor;
    return Listener(
      onPointerDown: (_) => controller.activatePane(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _tabRowHeight(context),
            child: DragTarget<Object>(
              onWillAcceptWithDetails: (details) =>
                  _accepts(drops, details.data),
              onAcceptWithDetails: (details) => _dropped(
                controller,
                drops,
                details.data,
                TomAreaPaneDrop(areaId: areaId, paneIndex: index),
              ),
              builder: (context, _, _) => Row(
                children: [
                  Expanded(
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (var i = 0; i < pane.editors.length; i++)
                          _EditorTab(
                            controller: controller,
                            areaId: areaId,
                            paneIndex: index,
                            editor: pane.editors[i],
                            index: i,
                            front: i == pane.active,
                            activePane: active,
                          ),
                      ],
                    ),
                  ),
                  if (split.grade.isVisible)
                    ForgeNotPermitted.grade(
                      grade: split.grade,
                      child: IconButton(
                        key: TomAreaLayout.frameActionKey('${split.id}.$index'),
                        tooltip: texts.resolve(split.title),
                        iconSize: ForgeDimensions.iconToolbar,
                        icon: Icon(split.icon),
                        onPressed:
                            canSplit &&
                                split.grade.isInteractive &&
                                front != null
                            ? () => controller.split(
                                index,
                                areaId: areaId,
                                editor: front,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final band = edgeBand(constraints.maxWidth);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    DragTarget<Object>(
                      key: TomAreaLayout.paneBodyKey(index),
                      onWillAcceptWithDetails: (details) =>
                          _accepts(drops, details.data),
                      onAcceptWithDetails: (details) => _dropped(
                        controller,
                        drops,
                        details.data,
                        TomAreaPaneDrop(areaId: areaId, paneIndex: index),
                      ),
                      builder: (context, candidates, _) => DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          border: candidates.isEmpty
                              ? null
                              : Border.all(
                                  color: Theme.of(context).colorScheme.primary,
                                  width: 2,
                                ),
                        ),
                        child: IndexedStack(
                          index: pane.editors.isEmpty
                              ? 0
                              : pane.active.clamp(0, pane.editors.length - 1),
                          sizing: StackFit.expand,
                          children: [
                            if (pane.editors.isEmpty)
                              const _EmptyPanes()
                            else
                              for (final editor in pane.editors)
                                KeyedSubtree(
                                  key: ObjectKey(editor),
                                  child: api == null
                                      ? Builder(builder: editor.buildMain)
                                      : ForgeEditorSurface(
                                          api: api!,
                                          editor: editor,
                                        ),
                                ),
                          ],
                        ),
                      ),
                    ),
                    if (canSplit)
                      for (final before in [true, false])
                        Positioned(
                          top: 0,
                          bottom: 0,
                          width: band,
                          left: before ? 0 : null,
                          right: before ? null : 0,
                          child: DragTarget<Object>(
                            key: TomAreaLayout.paneEdgeKey(index, before),
                            onWillAcceptWithDetails: (details) =>
                                _accepts(drops, details.data),
                            onAcceptWithDetails: (details) => _dropped(
                              controller,
                              drops,
                              details.data,
                              TomAreaPaneDrop(
                                areaId: areaId,
                                paneIndex: index,
                                edge: before
                                    ? TomAreaPaneEdge.left
                                    : TomAreaPaneEdge.right,
                              ),
                            ),
                            builder: (context, candidates, _) =>
                                candidates.isEmpty
                                ? const SizedBox.expand()
                                : ColoredBox(
                                    color: Theme.of(context).colorScheme.primary
                                        .withValues(alpha: 0.2),
                                  ),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorTab extends StatelessWidget {
  const _EditorTab({
    required this.controller,
    required this.areaId,
    required this.paneIndex,
    required this.editor,
    required this.index,
    required this.front,
    required this.activePane,
  });

  final TomAreaLayoutController controller;
  final String areaId;
  final int paneIndex;
  final ForgeEditor editor;
  final int index;
  final bool front;
  final bool activePane;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = TomAreaLayoutTexts.textScope;
    final closeGrade = texts.auth('panes.closeTabIconButton');
    final tab = DragTarget<_EditorDrag>(
      onWillAcceptWithDetails: (details) => details.data.editor != editor,
      onAcceptWithDetails: (details) => controller.moveEditor(
        details.data.editor,
        areaId: areaId,
        paneIndex: paneIndex,
        index: index,
      ),
      builder: (context, candidates, _) => InkWell(
        key: TomAreaLayout.editorTabKey(editor),
        onTap: () => controller.bringToFront(editor),
        child: Container(
          padding: const EdgeInsets.only(left: 10),
          decoration: BoxDecoration(
            color: front ? theme.colorScheme.surface : null,
            border: Border(
              left: candidates.isEmpty
                  ? BorderSide.none
                  : BorderSide(color: theme.colorScheme.primary, width: 2),
              bottom: BorderSide(
                color: front && activePane
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(editor.icon, size: ForgeDimensions.iconToolbar),
              const SizedBox(width: 6),
              ValueListenableBuilder<String>(
                valueListenable: editor.title,
                builder: (context, title, _) => ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: editor.isDirty,
                builder: (context, dirty, _) => dirty
                    ? Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          Icons.circle,
                          size: 8,
                          semanticLabel: texts.text(
                            'panes.modifiedIcon.semanticLabel',
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (closeGrade.isVisible)
                ForgeNotPermitted.grade(
                  grade: closeGrade,
                  child: IconButton(
                    key: TomAreaLayout.closeTabKey(editor),
                    tooltip: texts.text('panes.closeTabIconButton.tooltip'),
                    iconSize: 14,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close),
                    onPressed: closeGrade.isInteractive
                        ? () => controller.closeEditor(editor)
                        : null,
                  ),
                )
              else
                const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
    return Draggable<_EditorDrag>(
      data: _EditorDrag(editor),
      feedback: Material(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: ValueListenableBuilder<String>(
            valueListenable: editor.title,
            builder: (context, title, _) => Text(title),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: tab),
      child: tab,
    );
  }
}
