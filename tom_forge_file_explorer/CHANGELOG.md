# Changelog

## Unreleased

- **Filter presets by id**: the settings store a preset's id (`allFiles`,
  `textFiles`, `questFolder` for the built-ins, the name for the user's own),
  and the filter button and the preset menu show `ForgeFilterPreset.label()`,
  the name from `tom_file_session`'s resource file. A stored English name
  still selects its preset (`ForgeBuiltInPresets.presetIdOf`). Takes
  `tom_file_session` 2.0.0.

## 0.2.0

- **Texts in its resource file, elements declared**: the explorer draws no
  English of its own. Its words are in
  `lib/resources/tom_forge_file_explorer_en.json` and read under its module's
  scope (`ForgeFileExplorerView.textScope`, passed by the module and
  `forApi`): the module's name, the Explorer tab's title (`groupTitle`), the
  view's title and empty text, the context menu, the rename, new-file,
  new-folder and add-folder prompts, the delete confirmation, the root
  switcher, the filter button, the rules dialog, the hidden list and the
  footer. Its menus, dialogs, fields and buttons are declared in
  `_auth.json` with their own grades; rename, new file and new folder are
  tagged `edit`, delete `edit` and `destructive`. Hosts construct the module
  in the scope they mount its texts under (`explorer` in Tom Forge).
- `forgeExplorerParseRules` answers its problems as
  `ForgeExplorerRuleProblem` values (line, `ForgeExplorerRuleProblemKind`,
  detail), which the rules dialog words; `ForgeExplorerHiddenEntry.rule` is
  empty when no rule names the entry.

- The tree lists on Windows: its keys are the URIs' paths, `/`-separated on
  every host (`forgeExplorerPathOf`, `forgeExplorerUriOf`); `toFilePath()`
  gave `C:\w\a.md` there, which the explorer split at `/`.

- **Filter rules, the hidden count and registered roots, opt-in** (the file
  tree features of Webwork's Workspace browser, D36 §2–§4): `filter` and
  `filterPresets` (`tom_file_session`'s `ForgeFilter`, last match deciding,
  and its built-in presets) with a header filter button (presets,
  **Edit rules…** as text, **Show hidden entries**); the tree drawn from a
  bounded background walk (`walkLimit`, default 50000; the footer says
  *Stopped after N entries*); the footer's **N hidden** with the list of
  hidden entries and their rules, and a per-folder count; `rootSwitcher`
  with **Add folder…** (`pickFolder`, else a path prompt) and
  **Remove from list**; the roots, the root shown and each root's filter
  kept through the kit's state store (`stateStore`, `stateKey`). On the
  constructor, `ForgeFileExplorerView.forApi` and `forgeFileExplorerModule`;
  without them the explorer is unchanged. The `[FX]` trail
  (`kForgeFileExplorerDebug`).

- **Open With ▸** in a file row's context menu, after Open, for a file with
  more than one editor: built from the application's editor picker
  (`ForgeFileExplorerView.editorPicker`, `ForgeKitApi.editorPicker` for
  `forApi`) with the kit's `forgeOpenWithMenuEntry` — the editors to open
  the file in once and **Set default for .ext ▸**.

## 0.1.0

- `ForgeFileExplorerView`, moved out of `tom_forge_shell` onto the kit (it
  opens files through `ForgeOpenFileAt` and shares its selection through a
  `ForgeExplorerSelection` instead of the shell's layout controller and
  state), and `forgeFileExplorerModule()`, the module that contributes it
  with its placement hint.
