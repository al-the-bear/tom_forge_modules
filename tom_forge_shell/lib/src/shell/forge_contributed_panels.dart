import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart' show ForgePanelLocation;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import '../model/forge_application.dart';

/// The panel the panel shell shows a contributed view of [role] in: the
/// views to find and choose what to work on on the left, the details of
/// what the user works on on the right, what the application reports at the
/// bottom.
ForgePanelLocation forgePanelLocationOf(ForgeViewRole role) => switch (role) {
  ForgeViewRole.navigation => ForgePanelLocation.left,
  ForgeViewRole.details => ForgePanelLocation.right,
  ForgeViewRole.messages => ForgePanelLocation.bottom,
};

/// The tabs of the side or bottom panel [location], made from the views the
/// modules of [registry] contribute with a placement hint
/// ([forgeContributedViews]) whose role the shell shows there
/// ([forgePanelLocationOf]): one tab per hint group, titled by the group
/// (else the view's title) with the group's icon (else the first view's),
/// its sections the group's views; tabs and sections ordered by the hints'
/// order (a group by its first view), the registration order breaking ties.
///
/// A view is graded under its module's scope (`views.<name>View`,
/// `forgeViewAuth`): one of grade none is left out here, when the tabs are
/// made; the body of a view follows its grade on every build
/// (`forgeViewBody`: an inactive placeholder for a disabled view, a
/// read-only subtree for one the user may only read).
///
/// The shell names no view: an application lays its panels out from these
/// tabs, adds its own beside them or leaves them out. Views without a hint
/// are not placed. Empty when no module contributes a view for [location];
/// the lists are growable, as the scaffold edits a layout's tabs in place.
List<PanelTabConfig> forgeContributedPanelTabs(
  ForgeKitModuleRegistry registry,
  ForgePanelLocation location,
) {
  final placed = [
    for (final contributed in forgeContributedViews(registry))
      if (contributed.hint case final hint?
          when forgePanelLocationOf(hint.role) == location)
        // A view the user may not see has no section, and a tab left
        // without a section is not made (UI authorization).
        if (forgeViewAuth(contributed.view).isVisible)
          (view: contributed.view, hint: hint, module: contributed.module),
  ];
  final indexed =
      [for (var i = 0; i < placed.length; i++) (index: i, entry: placed[i])]
        ..sort((a, b) {
          final byOrder = a.entry.hint.order.compareTo(b.entry.hint.order);
          return byOrder != 0 ? byOrder : a.index.compareTo(b.index);
        });
  final groups =
      <
        String,
        List<
          ({ForgeView view, ForgeViewPlacementHint hint, ForgeKitModule module})
        >
      >{};
  for (final item in indexed) {
    final entry = item.entry;
    final group = entry.hint.group ?? entry.view.title.value;
    groups.putIfAbsent(group, () => []).add(entry);
  }
  return [
    for (final MapEntry(key: group, value: entries) in groups.entries)
      PanelTabConfig(
        // The first view of the group that words the group's title names
        // it, in its module's texts; else the group's key.
        title:
            entries
                .where((e) => e.hint.groupTitle != null)
                .map((e) => e.module.textScope.resolve(e.hint.groupTitle!))
                .firstOrNull ??
            group,
        icon:
            entries
                .map((e) => e.hint.groupIcon)
                .firstWhere((icon) => icon != null, orElse: () => null) ??
            entries.first.view.icon,
        sections: [for (final entry in entries) entry.view],
      ),
  ];
}

/// The tab of the shell's terminals ([PanelTabConfig.terminalSections]),
/// made from the placement a module of [registry] contributes for them
/// ([forgeTerminalSectionsHint]; `tom_forge_terminal`'s module gives one):
/// titled by its group title in the contributing module's scope (else its
/// group, else its id; [forgeTerminalSectionsTitle]), with its group icon
/// (else a terminal icon), no sections yet (the scaffold adds one per open
/// terminal). Null when no module contributes a placement: the shell shows
/// no terminal tab. An application puts it in the panel the hint's role maps
/// to ([forgePanelLocationOf]); the scaffold keeps the terminals of the
/// bottom panel's.
PanelTabConfig? forgeContributedTerminalTab(ForgeKitModuleRegistry registry) {
  final hint = forgeTerminalSectionsHint(registry);
  if (hint == null) return null;
  return PanelTabConfig(
    title: forgeTerminalSectionsTitle(registry) ?? hint.id,
    icon: hint.groupIcon ?? Icons.terminal,
    sections: [],
    terminalSections: true,
  );
}

/// A panel layout made from the contributed views alone
/// ([forgeContributedPanelTabs] for the left, right and bottom panels) with
/// [middlePanels]: what an application shows when it lays out nothing but
/// the views its modules contribute. With no view contributed every side
/// panel is empty, and the shell still starts.
PanelLayout forgeContributedPanelLayout(
  ForgeKitModuleRegistry registry, {
  double leftSize = 250,
  double rightSize = 220,
  double bottomSize = 180,
  List<MiddlePanelConfig> middlePanels = const [MiddlePanelConfig()],
}) => PanelLayout(
  leftPanel: PanelConfig(
    initialSize: leftSize,
    tabs: forgeContributedPanelTabs(registry, ForgePanelLocation.left),
  ),
  rightPanel: PanelConfig(
    initialSize: rightSize,
    tabs: forgeContributedPanelTabs(registry, ForgePanelLocation.right),
  ),
  bottomPanel: PanelConfig(
    initialSize: bottomSize,
    tabs: forgeContributedPanelTabs(registry, ForgePanelLocation.bottom),
  ),
  middlePanels: [...middlePanels],
);
