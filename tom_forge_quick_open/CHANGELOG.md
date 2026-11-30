# Changelog

## Unreleased

- **Texts and UI authorization.** No English in the code: every text is
  in `lib/resources/tom_forge_quick_open_en.json`, read under the module's scope (the
  module hands its `textScope` to what it constructs; widgets with fixed
  texts are `tom_flutter_ui` components or read by id), the tab's title is
  the placement hint's `groupTitle` where the package has one.
  `lib/resources/tom_forge_quick_open_auth.json` declares its elements; its option toggles (`options.*IconButton`) are graded.
- A module's actions are listed with their titles read under the module's
  text scope (`forgeModuleActions`).

## 0.1.0

- `ForgeQuickOpen`, moved out of `tom_forge_shell` onto the kit (it takes a
  `ForgeKitApi`: the actions of its registry and of its modules through
  `ForgeKitModulesHost`, the open editors of its state, the workspace folder
  of the state's `ForgeWorkspaceRoot`; the mode is the kit's
  `ForgeQuickOpenMode`), `ForgeQuickOpen.fromRequest`, and
  `forgeQuickOpenModule()`, the module that contributes it as a
  `ForgeQuickOpenExtra` for every mode.
