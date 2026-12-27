# Changelog

## 0.1.0

- `TomAreaCustomMiddle.editor`: the editor an application's own middle panel shows is the layout's active editor while its area is shown, and follows it, so the frame's undo, redo and save act on it (webwork 07_woneb9).
- A side panel's icon tab strip reckons an icon at the platform's tap target where it is padded (48 on a touch platform), and counts only the tabs it shows, so a strip of many tabs scrolls instead of overflowing beside the title (webwork 07_woneb2).
- `TomAreaTab.badge` (a count beside a tab's title, none at zero) and `TomAreaLayoutController.toggleBottomTab` (a bottom tab's own show-and-hide command) (webwork 06_woneb7, D4 §2.11).
- The right panel's harmoniums are kept once for the whole panel (`right.harmoniums`), not per area; `revealRightTab` brings a right-panel tab to front and opens the panel, as the overlay in a narrow window (webwork 06_woneb5, D4 §2.10).
- An editor tab's dirty dot follows its dirty state and title extension, with the extension as its tooltip ("Modified" without one) and a key (`TomAreaLayout.dirtyKey`) (webwork 06_woneb3, D4 §4.3).
- Maximizing, narrow windows, items from another area and focus regions (webwork 06_woneb2, D4 §2.2, §2.6, §2.8): `maximize` / `maximizeFocused` / `restoreMaximized` with `TomAreaMaximizable` and `TomAreaMaximizeMode` (buttons on the panes, the bottom and the right panel; Escape restores; per area and stored, the right panel's global); the right panel below 1000 lp and the left panel below 800 lp collapse to strips that open over the middle panel (`overlayPanel`); `homeAreaOf` and `moveToHomeArea` (an editor's tab carries its home area's button); `TomAreaRegion`, `focusRegion`, `focusNextRegion`; frame actions `maximizeMiddle`, `maximizeAll`, `focusNextRegion`, `focusPreviousRegion`. An editor keeps its widgets' state when it moves between panes and areas (a global key).

- The icon bar's groups (`iconBarGroups`) are drawn by `ForgeActionBar` with `scrolls: true`: a row too narrow scrolls sideways and no group leaves it (webwork 06_woneb14, D4 §2.4).

- For an application's tabs as kit editors (webwork 06_woneb13): an editor's own state (`ForgeEditor.saveState`) is kept with its URI in the layout and handed back after the restart (`editorStateChanged` writes it again); an area's own state (`TomAreaRegistration.state`) is kept with the area and restored before its panes; `TomAreaPanes.drops` (`TomAreaDropHandler`, `TomAreaPaneDrop`, `TomAreaPaneEdge`) takes the application's own drags on the panes, their tab rows and edges; `TomAreaPanes.below` draws a panel of the application's under the panes; `removeEditor` takes an editor out without the close question; pane keys `paneBodyKey`, `paneEdgeKey`, `emptyPanesKey`.

- The area layout on Forge's kit (Webwork D4 §2): areas registered by the
  application (`TomAreaRegistration`), switched from an action bar with
  configuration and account pinned at its bottom, hidden and reordered there;
  per area a left panel of tabs, a middle panel of 1–4 panes of kit editors
  or one the application draws (`TomAreaCustomMiddle`), and a bottom panel of
  tabs; one right panel across areas (`ForgeRightPanel`); the harmonium
  (`TomHarmonium`); draggable separators; the icon bar and the status line
  drawn by `tom_forge_shared_ui`.
- `TomAreaLayoutController` implements the kit's `ForgeEditorHost`
  (placement hint `TomAreaPlacement`) and keeps the layout through a
  `ForgeStateStore`, written once per gesture and never before `restore`.
- Texts in `lib/resources/tom_area_layout_en.json`, elements declared in
  `tom_area_layout_auth.json`, each shown by its grade.
