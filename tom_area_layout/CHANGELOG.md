# Changelog

## 0.1.0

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
