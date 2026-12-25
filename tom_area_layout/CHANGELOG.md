# Changelog

## 0.1.0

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
