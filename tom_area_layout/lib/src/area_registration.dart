import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeEditor, ForgeRightPanelTab;

import 'harmonium.dart';

/// A text the application words in its own resources, read when it is
/// shown (so a changed language shows on the next build).
typedef TomAreaText = String Function();

/// A grade the application reads in its own scope during build
/// (`textScope.auth('<id>')`); the layout narrows a tab's by its area's.
typedef TomAreaGrade = TomAuthState Function();

/// One tab of an area's left or bottom panel: what it is called and what it
/// shows — one view ([builder]) or a stack of views ([sections], drawn as a
/// harmonium).
@immutable
class TomAreaTab {
  /// A tab of one view.
  const TomAreaTab({
    required this.id,
    required this.title,
    required this.icon,
    required WidgetBuilder this.builder,
    this.grade,
    this.available,
    this.badge,
  }) : sections = const [];

  /// A tab holding several views, each a section of a harmonium.
  const TomAreaTab.sections({
    required this.id,
    required this.title,
    required this.icon,
    required this.sections,
    this.grade,
    this.available,
    this.badge,
  }) : builder = null;

  /// Unique within its panel of its area: the remembered layout is keyed by
  /// it.
  final String id;

  final TomAreaText title;
  final IconData icon;

  /// The view; null for a tab of [sections].
  final WidgetBuilder? builder;

  /// The views of a harmonium tab; empty for a tab of one view.
  final List<TomHarmoniumSection> sections;

  /// The tab's grade, narrowed by its area's; null: full.
  final TomAreaGrade? grade;

  /// Whether the tab is there now (a root that cannot serve it, a feature not
  /// set up); asked during build. Null: always.
  final bool Function()? available;

  /// Whether the tab is shown now.
  bool get isAvailable => available?.call() ?? true;

  /// A count the tab button shows beside its title (a bottom tab's Problems
  /// count); none while it is zero. Null: no badge.
  final ValueListenable<int>? badge;
}

/// What an area's middle panel shows.
sealed class TomAreaMiddle {
  const TomAreaMiddle();
}

/// The layout's own 1–4 panes, each a tab row of kit editors: where
/// [ForgeEditorHost] places the editors of this area.
class TomAreaPanes extends TomAreaMiddle {
  const TomAreaPanes({this.emptyState, this.drops, this.below});

  /// What the middle panel shows while nothing is open (create, open, a
  /// recent list); null: the layout's own empty text.
  final WidgetBuilder? emptyState;

  /// What else the panes take when it is dropped on them (an item dragged
  /// from a list of the application's); null: kit editors' tabs only.
  final TomAreaDropHandler? drops;

  /// What the middle panel shows below the panes (a panel of the
  /// application's that belongs to the editors, e.g. an agent's trail),
  /// given the middle panel's height; it sizes itself, the panes take the
  /// rest. Null: nothing.
  final Widget Function(BuildContext context, double available)? below;
}

/// Drops of the application's own kind on an area's panes: what it is
/// [accepts], and what a drop does ([drop]) — on a pane's tab row or body
/// ([TomAreaPaneDrop.pane]), or on its left or right edge, where a new pane
/// is wanted ([TomAreaPaneDrop.newPaneBefore] / `newPaneAfter`).
class TomAreaDropHandler {
  const TomAreaDropHandler({required this.accepts, required this.drop});

  /// Whether [data] is something the panes take.
  final bool Function(Object data) accepts;

  /// Handles a drop of [data] where [at] says.
  final void Function(Object data, TomAreaPaneDrop at) drop;
}

/// Where something was dropped on an area's panes: pane [paneIndex] of area
/// [areaId], on the pane itself or on one of its edges.
@immutable
class TomAreaPaneDrop {
  const TomAreaPaneDrop({
    required this.areaId,
    required this.paneIndex,
    this.edge,
  });

  final String areaId;
  final int paneIndex;

  /// Null for a drop on the pane; [TomAreaPaneEdge.left] or `right` for one
  /// on an edge, which asks for a new pane on that side.
  final TomAreaPaneEdge? edge;
}

/// A pane's left or right edge.
enum TomAreaPaneEdge { left, right }

/// A middle panel the application draws itself ([builder]), with the state
/// it keeps across restarts ([state]). Editors are not placed here by the
/// editor host.
class TomAreaCustomMiddle extends TomAreaMiddle {
  const TomAreaCustomMiddle({required this.builder, this.state, this.editor});

  final WidgetBuilder builder;

  /// The editor the panel shows, if any: while the area is shown it is the
  /// layout's active editor, so the frame's standard actions (undo, redo,
  /// save) act on it. Null: the panel shows no editor.
  final ValueListenable<ForgeEditor?>? editor;

  /// How the middle panel is saved with the layout; null: it keeps none.
  final TomAreaMiddleState? state;
}

/// The state an application's own middle panel keeps in the layout document:
/// written when [changes] notifies (never before the restore has run), and
/// handed back to [restore] at the start.
class TomAreaMiddleState {
  const TomAreaMiddleState({
    required this.save,
    required this.restore,
    required this.changes,
  });

  /// The JSON-compatible state to keep.
  final Object? Function() save;

  /// Puts back what [save] wrote (null: nothing was kept). The layout waits
  /// for it before it writes anything.
  final Future<void> Function(Object? state) restore;

  /// Notifies when [save] would answer something new.
  final Listenable changes;
}

/// One area an application registers: one kind of work, with an entry in the
/// action bar and its own left, middle and bottom panels.
@immutable
class TomAreaRegistration {
  const TomAreaRegistration({
    required this.id,
    required this.title,
    required this.icon,
    this.leftTabs = const [],
    this.middle = const TomAreaPanes(),
    this.bottomTabs = const [],
    this.rightTabs = const [],
    this.badge,
    this.grade,
    this.available,
    this.state,
  });

  /// Unique among the areas: the layout and the action bar's order are keyed
  /// by it.
  final String id;

  final TomAreaText title;
  final IconData icon;

  final List<TomAreaTab> leftTabs;
  final TomAreaMiddle middle;
  final List<TomAreaTab> bottomTabs;

  /// The right-panel tabs the area adds while it is active, after the global
  /// ones.
  final List<ForgeRightPanelTab> rightTabs;

  /// A count shown on the area's entry (due reminders, unread messages);
  /// nothing while it is zero.
  final ValueListenable<int>? badge;

  /// The area's grade; `none` leaves it out of the action bar and the
  /// layout. Null: full.
  final TomAreaGrade? grade;

  /// Whether the area is there now; asked during build. Null: always.
  final bool Function()? available;

  /// State of the area's own kept with the layout (what an application
  /// holds beside the panes, e.g. the documents open), restored before the
  /// area's panes; null: none.
  final TomAreaMiddleState? state;
}

/// The two entries pinned at the bottom of the action bar. They show in the
/// left panel only: the middle and bottom panels keep the area shown before.
enum TomPinnedAreaKind {
  /// The application's settings.
  configuration,

  /// The person: identity, sign-in, teams.
  account,
}

/// What a pinned entry shows in the left panel.
@immutable
class TomPinnedArea {
  const TomPinnedArea({required this.tabs, this.grade});

  /// Its left-panel tabs.
  final List<TomAreaTab> tabs;

  /// Its grade, narrowed by the entry's own (`areas.configurationTab`,
  /// `areas.accountTab`); null: full.
  final TomAreaGrade? grade;
}
