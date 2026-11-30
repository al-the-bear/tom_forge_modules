# Changelog

## Unreleased

- **Texts and UI authorization.** No English in the code: every text is
  in `lib/resources/tom_forge_command_palette_en.json`, read under the module's scope (the
  module hands its `textScope` to what it constructs; widgets with fixed
  texts are `tom_flutter_ui` components or read by id), the tab's title is
  the placement hint's `groupTitle` where the package has one.
  `lib/resources/tom_forge_command_palette_auth.json` declares its elements; its own commands (`commands.*Action`) are graded.
- A module's actions are listed with their titles read under the module's
  text scope (`forgeModuleActions`).

## 0.1.0

- `ForgeCommandPalette`, moved out of `tom_forge_shell` onto the kit (it
  takes a `ForgeKitApi` — `api:` instead of `shellApi:` — and the actions of
  its modules through `ForgeKitModulesHost`; Toggle Left / Right Panel call
  `onTogglePanel`, else run `forge.toggleLeftPanel` /
  `forge.toggleRightPanel`), `ForgeCommandPalette.fromRequest`, and
  `forgeCommandPaletteModule()`, the module that contributes it as a
  `ForgeQuickOpenExtra` for the all and actions modes.
