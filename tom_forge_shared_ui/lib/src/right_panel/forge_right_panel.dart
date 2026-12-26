import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import '../forge_dimensions.dart';

/// Draws a [ForgeRightPanelModel]: a strip of tab buttons (the global tabs,
/// then the active area's; a global tab with things arrived on it, or with a
/// count of its own, carries a badge) above the subpanels of the tab in
/// front, each an accordion section that opens and closes and whose open
/// height the user drags — or the tab's own view, filling the panel.
///
/// Every change goes to the model, which keeps it per area; the widget holds
/// no layout of its own. It imposes no width: the host places it.
class ForgeRightPanel extends StatelessWidget {
  const ForgeRightPanel({super.key, required this.model, this.trailing});

  final ForgeRightPanelModel model;

  /// Widgets at the end of the tab strip, after the tabs (a host's panel
  /// buttons); none by default.
  final List<Widget>? trailing;

  /// The keys of the panel's parts, for hosts and tests.
  static Key tabKey(String tabId) => ValueKey('forge.rightPanel.tab.$tabId');
  static Key badgeKey(String tabId) =>
      ValueKey('forge.rightPanel.badge.$tabId');
  static Key viewKey(String tabId) => ValueKey('forge.rightPanel.view.$tabId');
  static Key subpanelKey(String tabId, String subpanelId) =>
      ValueKey('forge.rightPanel.subpanel.$tabId.$subpanelId');
  static Key resizeKey(String tabId, String subpanelId) =>
      ValueKey('forge.rightPanel.resize.$tabId.$subpanelId');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final tabs = model.tabs;
      final frontId = model.frontTabId;
      final front = tabs.where((t) => t.id == frontId).firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TabStrip(
            model: model,
            tabs: tabs,
            frontId: frontId,
            trailing: trailing,
          ),
          const Divider(height: 1),
          Expanded(
            child: switch (front) {
              null => const SizedBox.shrink(),
              ForgeRightPanelTab(:final view?) => KeyedSubtree(
                key: ForgeRightPanel.viewKey(front.id),
                child: view.buildMain(context),
              ),
              _ => _Subpanels(model: model, tab: front),
            },
          ),
        ],
      );
    },
  );
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.model,
    required this.tabs,
    required this.frontId,
    this.trailing,
  });

  final ForgeRightPanelModel model;
  final List<ForgeRightPanelTab> tabs;
  final String? frontId;
  final List<Widget>? trailing;

  @override
  Widget build(BuildContext context) {
    final globalIds = {for (final t in model.globalTabs) t.id};
    final strip = ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final tab in tabs)
          _TabButton(
            model: model,
            tab: tab,
            selected: tab.id == frontId,
            global: globalIds.contains(tab.id),
          ),
      ],
    );
    final trailing = this.trailing;
    return SizedBox(
      height: ForgeDimensions.tabBarHeight,
      child: trailing == null || trailing.isEmpty
          ? strip
          : Row(
              children: [
                Expanded(child: strip),
                ...trailing,
              ],
            ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.model,
    required this.tab,
    required this.selected,
    required this.global,
  });

  final ForgeRightPanelModel model;
  final ForgeRightPanelTab tab;
  final bool selected;
  final bool global;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget icon = Icon(
      tab.icon,
      size: ForgeDimensions.iconTab,
      color: selected ? scheme.primary : scheme.onSurfaceVariant,
    );
    if (global) {
      icon = ValueListenableBuilder<int>(
        valueListenable: model.badge(tab.id),
        builder: (context, count, child) => Badge(
          key: ForgeRightPanel.badgeKey(tab.id),
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: child,
        ),
        child: icon,
      );
    }
    return Tooltip(
      message: tab.title,
      child: InkWell(
        key: ForgeRightPanel.tabKey(tab.id),
        onTap: () => model.bringToFront(tab.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: selected ? scheme.primary : Colors.transparent,
              ),
            ),
          ),
          child: icon,
        ),
      ),
    );
  }
}

class _Subpanels extends StatelessWidget {
  const _Subpanels({required this.model, required this.tab});

  final ForgeRightPanelModel model;
  final ForgeRightPanelTab tab;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final sub in tab.subpanels)
          _Subpanel(model: model, tab: tab, sub: sub),
      ],
    ),
  );
}

class _Subpanel extends StatelessWidget {
  const _Subpanel({required this.model, required this.tab, required this.sub});

  final ForgeRightPanelModel model;
  final ForgeRightPanelTab tab;
  final ForgeRightPanelSubpanel sub;

  @override
  Widget build(BuildContext context) {
    final open = model.isSubpanelOpen(tab.id, sub.id);
    final hints = sub.view.sizeHints;
    final height =
        (model.subpanelSize(tab.id, sub.id) ?? hints.preferredSize.height)
            .clamp(hints.minSize.height, hints.maxSize.height)
            .toDouble();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ForgeRightPanel.subpanelKey(tab.id, sub.id),
          onTap: () => model.setSubpanelOpen(tab.id, sub.id, !open),
          child: SizedBox(
            height: ForgeDimensions.sectionHeaderHeight,
            child: Row(
              children: [
                Icon(
                  open ? Icons.expand_more : Icons.chevron_right,
                  size: ForgeDimensions.iconToolbar,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: ValueListenableBuilder<String>(
                    valueListenable: sub.view.title,
                    builder: (context, title, _) => Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (open) ...[
          SizedBox(height: height, child: sub.view.buildMain(context)),
          GestureDetector(
            key: ForgeRightPanel.resizeKey(tab.id, sub.id),
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) => model.setSubpanelSize(
              tab.id,
              sub.id,
              (height + details.delta.dy)
                  .clamp(hints.minSize.height, hints.maxSize.height)
                  .toDouble(),
            ),
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeRow,
              child: SizedBox(
                height: ForgeDimensions.dividerHitTarget / 2,
                child: Center(
                  child: Divider(
                    height: ForgeDimensions.dividerVisual,
                    thickness: ForgeDimensions.dividerVisual,
                    color: theme.dividerColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
