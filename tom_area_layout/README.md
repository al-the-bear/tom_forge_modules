# Tom Area Layout

A full-screen application layout of **areas** on Tom Forge's kit
(`tom_forge_kit`), drawn with Forge's shared look (`tom_forge_shared_ui`): the
layout Webwork's desktop, web and tablet application runs on (Webwork D4 §2).
It names no application, so another application on the kit can take it as
its layout too; it never takes Forge's panel shell.

## What the layout offers

- **The action bar:** a narrow column at the far left with one entry per
  registered area, in the registered order, and the **configuration** and
  **account** entries pinned at its bottom. The user hides an entry and shows
  it again (its context menu, a right click or a long press) and reorders the
  entries by dragging; configuration and account cannot be hidden. An entry
  carries the area's badge while it counts something.
- **Per area:** a **left panel** of tabs, a **middle panel** and a **bottom
  panel** of tabs. Switching areas opens and closes nothing: each area keeps
  its left tab, panes, editors, bottom panel and sizes, and its views stay
  built, so their state (a scroll position, a field's text) survives the
  switch. Choosing the area on show again hides its left panel; once more
  shows it.
- **Configuration and account** show in the left panel only; the middle and
  bottom panels keep showing the area that was on show.
- **The middle panel** is either the layout's own **1–4 panes**, side by side,
  each a tab row of kit editors (`ForgeEditor`) — drag a tab within its row,
  onto another pane, or onto a pane's left or right edge to split it; a fifth
  pane is refused; closing a pane's last tab removes the pane — or a middle
  panel the application draws itself (`TomAreaCustomMiddle`; the editor it
  shows, `editor`, is the active editor while the area is shown). The panes take
  the application's own drags too (`TomAreaPanes.drops`: an item of its list
  dropped on a pane or its edge), and a panel of the application's can sit
  below them (`TomAreaPanes.below`).
- **State:** each editor's own state (`ForgeEditor.saveState`) is kept with
  its URI and handed back after the restart; an area's own state
  (`TomAreaRegistration.state`, e.g. the documents it has open) is kept with
  the area and restored before its panes. `removeEditor` takes out an editor
  whose subject went away, without the close question.
- **The editor host:** `TomAreaLayoutController` implements the kit's
  `ForgeEditorHost`. An editor goes to the area and pane its placement hint
  names (`TomAreaPlacement`), else to the active area's active pane, else to
  the first area that holds panes. `openEditorFor` brings an open editor to
  front instead of opening a second one. With the application's
  `ForgeKitApi` (`TomAreaLayout.api`) each editor is shown through a
  `ForgeEditorSurface`, which reports it to the kit and routes its keys.
- **One right panel** across areas: the global tabs always, an area's own
  tabs while it is active (`ForgeRightPanelModel`, drawn by
  `ForgeRightPanel`). `revealRightTab` brings one to front and opens the
  panel (the overlay in a narrow window); the right panel's harmoniums are
  kept once for the panel, not per area.
- **The harmonium** (`TomHarmonium`): a tab holding several views is a stack
  of collapsible sections; opening one closes the others unless they are
  pinned, and the open ones share the space with draggable separators. In the
  bottom panel the sections sit side by side, a collapsed one a narrow strip
  with its title written vertically.
- **Separators** size the left and right panels (180–640 lp, drawn at most
  half the window), the bottom panel (drawn at most half the height) and the
  panes (none below 96 lp); the middle panel never goes below
  `ForgeDimensions.middlePanelMinWidth`. The panel toggles at the end of the
  icon bar hide and show the left, bottom and right panels.
- **A bottom tab's command and badge**: `toggleBottomTab` shows the bottom
  panel on a tab, or hides it when that tab is already in front (a tab's own
  show-and-hide command); a tab's `badge` (a `ValueListenable<int>`) is drawn
  beside its title while it is not zero (`TomAreaLayout.tabBadgeKey`).
- **Maximizing** (D4 §2.6): the middle panel (its editors), the bottom
  panel and the right panel each carry two buttons — over the middle
  section (`TomAreaMaximizeMode.coverMiddle`: between the side panels,
  covering the middle and bottom panels) and over everything but the action
  bar and the status line (`coverAll`). The same button, or Escape in the
  maximized part, restores. The part moves into the cover with its state
  (`maximize`, `maximizeFocused`, `restoreMaximized`); an area keeps its
  maximized part across switches and restarts, the right panel's is global.
- **Narrow windows** (D4 §2.8): below `TomAreaLayout.collapseRightBelow`
  (1000 lp) the right panel is its tab strip with count badges, below
  `collapseLeftBelow` (800 lp) the left panel too; choosing a strip's tab (or,
  for the left panel, an action-bar entry) opens the panel over the middle
  panel, and a tap outside or Escape closes it (`overlayPanel`). Widening the
  window puts them back.
- **Items from another area** (D4 §2.2): with `homeAreaOf` the application
  says which area an editor's item belongs to; open elsewhere, its tab
  carries that area's icon as a button that moves it home
  (`moveToHomeArea`), with its state, or brings that area's own tab of the
  item to front and closes this one. An editor keeps its widgets' state
  whenever it moves between panes and areas.
- **Focus regions** (D4 §2.8): action bar, left, middle, bottom and right
  panel (`TomAreaRegion`, `focusRegion`, `focusNextRegion`), skipping the
  ones hidden or covered.
- **The icon bar** (`iconBar`, or `iconBarGroups` drawn by `ForgeActionBar`)
  and **the status line** (`statusBar`, or `statusItems` drawn by
  `ForgeStatusBar`): slots the application fills.
- **Persistence:** `restore(store:)` reads the stored layout back from a
  `ForgeStateStore` — the area on show, each area's panels, panes and
  editors (reopened through `editorFor`), a custom middle panel's own state
  (`TomAreaMiddleState`), the pinned entries' tabs, the right panel — and
  every change is written from then on, **once per gesture** and **never
  before the restore**, under `workspaceLayout`, `areaBar` and
  `forge.rightPanel.layouts`. An area the stored layout names that is not
  registered keeps its entry unused. `resetLayout()` puts every area back to
  the defaults and removes the stored layout.

## What an application registers

```dart
final layout = TomAreaLayoutController(
  areas: [
    TomAreaRegistration(
      id: 'notes',
      title: () => texts.text('areas.notesView.title'),
      icon: Icons.note_outlined,
      leftTabs: [
        TomAreaTab(
          id: 'list',
          title: () => texts.text('areas.notes.listTab.text'),
          icon: Icons.list,
          builder: (context) => const NoteList(),
        ),
      ],
      middle: TomAreaPanes(emptyState: (context) => const NotesWelcome()),
      bottomTabs: [/* ... */],
      grade: () => texts.auth('areas.notesView'),
    ),
  ],
  configuration: TomPinnedArea(tabs: [/* settings tiles */]),
  account: TomPinnedArea(tabs: [/* identity */]),
  rightTabs: [/* global ForgeRightPanelTabs */],
  editorFor: (uri) async => picker.editorFor(uri),
);
await layout.restore(store: myStateStore);

TomAreaLayout(
  controller: layout,
  api: kitApi,
  iconBarGroups: (context) => myIconBarGroups(),
  statusItems: (context) => myStatusItems(),
  statusRebuild: myStatusChanges,
);
```

An area's texts and grades are the application's: it words the titles in its
own resources and grades its areas and tabs in its own scope (`grade:`); an
area graded `none` has no entry and none of its panels, a tab's grade is
narrowed by its area's.

## Texts and authorization

The layout's own words are in `lib/resources/tom_area_layout_en.json` and its
elements are declared in `lib/resources/tom_area_layout_auth.json`: the
action bar (`areas.areaListView`), its pinned entries
(`areas.configurationTab`, `areas.accountTab`), the panels
(`panels.leftPanel`, `panels.bottomPanel`, `panels.rightPanel`), a tab's close
and home-area buttons (`panes.closeTabIconButton`,
`panes.openInAreaIconButton`) and the layout's actions
(`actions.toggleLeftPanelAction`, `actions.toggleBottomPanelAction`,
`actions.toggleRightPanelAction`, `actions.splitRightAction`,
`actions.maximizeMiddleAction`, `actions.maximizeAllAction`,
`actions.focusNextRegionAction`, `actions.focusPreviousRegionAction`,
`actions.pinSectionAction`, `actions.hideAreaAction`,
`actions.showAreaAction`). They are read at the root under the package's name
(`TomAreaLayoutTexts.textScope`), so every application that shows the layout
mounts `tom_area_layout` there (`buildkit :tom-resources`). Each element is
drawn by its grade: `none` not built, `disabled` and `read` shown inactive
with the not-permitted tooltip, `full` as it is.

## Tests

`flutter test` runs the controller's rules, the widget behaviours on a stub
application of two areas (maximizing, narrow windows, items from another
area and the focus regions in `area_layout_frame_test.dart`), the harmonium, the grades and both coverage
checks; the goldens (`--tags golden`) run on macOS.

## License

BSD-3-Clause; see `LICENSE`.
