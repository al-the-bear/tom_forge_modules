# Changelog

## 0.5.0

- **Advice while a value is typed** (tom_forge cfgadvice1): a setting that
  names an advisor (`ForgeSetting.advisor`, tom_forge_core 3.2.0) has its
  answer shown under the input as the user types, before anything is
  committed, without refusing the value (`ForgeSettingAdvice`):
  - the single-line text field (`ForgeSettingTomField`, any kind that names
    one) and the multiline text field (`ForgeSettingTextField`): the text;
  - the string list's add field: the list with the item being typed;
  - the string map: the map with the new key or the value being typed.
  Covered by `test/setting_advice_test.dart`.

## 0.4.0

- **A path picker that declines some settings** (tom_forge cfgpathpick1):
  `ForgePathPickerAvailability` (`canPickPath` on `ForgeConfigurationScope`,
  `ForgeConfigurationTile`, `forgeConfigurationTiles` and
  `ForgeSettingEditorRequest`, with `ForgeSettingEditorRequest.canPick`)
  says per path setting whether the application's `ForgePathPicker` picks
  for it. The path and tool-path editors show **Browse…** only where it does
  (a tool path is asked as the `ForgePathSetting` its picker gets). It goes
  with its picker: a tile's own `pickPath` takes the tile's `canPickPath`,
  the scope's picker the scope's. Without it every path setting can be
  browsed, as before (`test/path_picker_availability_test.dart`).
- The tile follows a `visibleWhen` / `enabledWhen` the application answers
  (`ForgeSettingCondition.hook`, tom_forge_core 3.1.0): it shows, hides,
  enables and disables the setting when the condition provider's `changes`
  fire (`test/hook_condition_test.dart`; tom_forge cfgcondhook1).

## 0.3.0

- A setting whose `enabledWhen` does not hold has its label under `Semantics(enabled: false)`: an inactive control to assistive technology, and so exempt from the contrast minimum as WCAG 1.4.3 exempts inactive controls (webwork 06_woneb17).
- **Texts in the package's resource file** (webwork 05d_woneb4):
  `ForgeConfigurationUiTexts` are `ForgeConfigurationUiText`s, entries
  `controls.*` of `lib/resources/tom_configuration_ui_en.json` read at the
  root under `tom_configuration_ui`; no English fallback is left.
  **Breaking** for an application that overrode the old
  `forge.configuration.ui.*` keys. The tiles' elements stay the
  contributing modules' (declared there with the `forgeConfiguration*AuthId`
  helpers), so the package has no `_auth.json`.
- Coverage tests; the tests install the kit libraries' texts
  (`test/support/library_texts.dart`).

- **On the forms package and the kernel's base**: the tiles take
  `tom_flutter_ui_forms` and `tom_core_kernel_base` instead of
  `tom_flutter_ui` and `tom_core_kernel`, the same names (`TomField`,
  `TomFormFieldFamily`, `TomFormStyleScope`, `TomFormLabels`,
  `TomSelectableItem`, `TomTextResourceProvider`, the observables) from the
  packages that hold them. With `tom_forge_kit` on the base as well, the
  full kernel's crypto (`tom_crypto`, `pointycastle`, `asn1lib`,
  `dart_jsonwebtoken`) is gone from the closure.
- **Narrow panels no longer overflow**: in a configuration panel narrower
  than a key binding row needs, the row puts its label on its own line and
  the capture field shrinks beside its buttons; the table's Reset all button
  goes below the search field; a run-time choice's loading text ends in an
  ellipsis.
- **Sections and groups are graded too**: a tile is narrowed by the grade
  of its section (`configuration.<description>Panel.<section>Section`), a
  group by its own (`...<section>Section.<group>Section`): a section of
  grade none is no tile, a group of grade none is left out with its
  settings, and a group's grade narrows its settings.
- The texts' English fallbacks write their parameters as `${name}` (Tom
  Core's text language).
- **UI authorization**: a tile is the element
  `configuration.<description>Panel` of the module that contributed the
  description and each setting a child named by its id and control
  (`themeModeSelect`). A tile of grade none is not built; a setting of grade
  none is not shown, a disabled one shows its label alone, and one the user
  may only read shows its value without editing, both under the
  not-permitted tooltip. A setting is never wider than its tile.
- A tile reads its section's texts under the text scope of the module that
  contributed the description (`ForgeConfigurationValues.textScopeOf`, or the
  tile's `textScope`), and its editors and dialogs under the same scope:
  `ForgeConfigurationLabels.resolveIn(context, text)` /
  `resolveOrNullIn`; `ForgeConfigurationTile.descriptionId`, `textScope`.
  `ForgeConfigurationLabels.lookup` / `resourcesInstalled` use the kit's
  `forgeTextLookup`.
- A tool path's status line shows the detector's message and, while the copy
  is not usable, its reason too; the help panel under it has the key
  `forge.configuration.toolPath.help.<setting id>`.
- `ForgeHelpPanelBuilder` takes a fourth argument, `recheck`: the help panel
  of a tool path asks its editor to check the value again (after an install,
  or on the panel's own *Check again*).
- Tiles fit narrow panels: below `ForgeConfigurationTileStyle.stackedBelowWidth`
  (280 px) an inline editor and the setting's buttons go on a line under the
  label; the colour field narrows with its row.

## 0.2.0

- **Editors for the new setting kinds** of `tom_forge_core`, so a component
  is described entirely by data; each runs the setting's hooks through the
  kit's `ForgeConfigurationValues`:
  - `fontFamily`: the name with a searchable font picker
    (`ForgeFontFamilyEditor`, `showForgeFontPicker`) over `choicesFor` — the
    suggestions, the provider's fonts drawn in their own font, the generic
    families, *Default font*, a *Fixed-width fonts only* filter for a code
    font, a typed name when custom names are allowed.
  - `keyBinding` / `keyChord`: `ForgeKeyCaptureField` — click, press a
    combination (a chord: strokes one after the other, *Done*), *Escape*
    cancels, *Clear* unbinds; labels per platform (`forgeKeyStrokeLabel`,
    `forgeKeyChordLabel`: `Ctrl+Shift+K`, `⇧⌘K`).
  - `keyBindingTable`: `ForgeKeyBindingTableEditor` — the catalogue's actions
    (`catalogueOf`, followed through its `changes`) with their bindings in
    effect, grouped, a search box, conflicts marked
    (`forgeKeyBindingConflicts`), per-row capture, reset, removal (the
    deleted bindings companion) and *Bind for every editor* (wildcard rows
    shown as *All editors*), *Reset all*.
  - `toolPath`: `ForgeToolPathEditor` — the path, *Browse…*, *Check again*,
    the detector's state line (`checkToolPath`), *Detect* with progress and
    *Stop* (`detectToolPath`) listing the candidates with state, version and
    source to *Use*, and the application's help panel while the tool is not
    usable.
  - `action`: `ForgeActionEditor` — the action's button with progress, *Stop*
    and result (`runAction`), or the flow's (`startFlow`).
  - `status`: `ForgeStatusEditor` — `statusOf`, followed through
    `watchStatus`, its items capped.
  - `date`, `time`, `dateTime`: `ForgeDateTimeEditor` with Material's date
    and time pickers within the setting's bounds, *Clear* when none is a
    value.
- **More from the existing kinds:** a colour opens a colour picker
  (`showForgeColorPicker`: saturation and brightness area, hue and opacity
  sliders, swatches, hex); a choice with a choices provider, and a string
  map's values with one, load at run time (`ForgeDynamicChoiceField`:
  *Loading…*, *None*, reloaded on the provider's changes); a choice that
  allows none offers *None*; a string map shows its default key first with
  its label (never removed) and normalises typed keys; an `int` or `double`
  with a `scale` shows the value in the shown unit and stores it scaled
  (`ForgeScaledNumberField`).
- **Behaviour widgets:** `ForgeHookButton` (a hook run with progress bar or
  spinner, message, *Stop*, result; confirmation first when the action asks
  one), `forgeHookButtonFor` (an action or a flow by id), `ForgeStatusView`,
  `ForgeStatusLevelIcon`, `ForgeSettingActionsBar`, and the flow runner
  (`showForgeFlowDialog` / `ForgeFlowDialog`: each step's title, message,
  link and code to copy, text / secret / one-time code fields, choices,
  waiting with polling, errors, *Cancel*).
- **The tile:** draws a section's groups (`ForgeSettingsGroup`) as headers
  with their help that fold the settings below them (`collapsed` starts
  folded); draws every setting's own actions (`ForgeSetting.actions`) under
  its editor; settings that keep no value get no reset button and the entry
  key `#<id>` (`forgeSettingEntryKey`); a result asking for a refresh reads
  the setting's state, choices and status again.
- `ForgeSettingEditorRequest` adds `values`, `refresh` / `requestRefresh`
  and `buildHelpPanel`; `ForgeConfigurationScope`, `ForgeConfigurationTile`
  and `forgeConfigurationTiles` take a `buildHelpPanel`
  (`ForgeHelpPanelBuilder`).
- `ForgeConfigurationUiTexts`: the new strings (`forge.configuration.ui.*`).
- The `[CU` trail logs the hook runs from the UI: actions and flows (run,
  outcome, steps), checks and detections, choices and fonts read, status
  reads and stream updates, catalogue reads, captures, refreshes.

## 0.1.0

- `ForgeConfigurationTile`: one section of a configuration description
  (`tom_forge_core`) as a tile — its title with icon and help, then each
  visible setting with its label, its editor, a reset-to-default button, its
  help on request and the reason a value was refused (a typed one, or a
  stored one the setting refuses). Values are read from and written through
  the kit's `ForgeConfigurationValues` (the state-store port).
- `ForgeConfigurationTileStyle`: the look every tile shares — padding,
  spacing, header spacing, density, corner radius, border, header and icons,
  the `tom_flutter_ui` field family and form style; `compact` preset.
  Colours from the theme (`ForgeShellTheme` when installed).
- `forgeConfigurationTiles(values)`: the tiles of every section in section
  order, for the application to arrange; `ForgeConfigurationScope` shares
  the values, editors, style, path picker and icon resolver with the tiles
  below it.
- `ForgeSettingEditorRegistry`: the editors by setting kind;
  `ForgeSettingEditorRegistry.standard()` holds one for every kind
  `tom_forge_core` defines, built on `tom_flutter_ui`'s form fields
  (`TomFormFieldFamily`, through `ForgeSettingTomField`) where one fits; a new
  kind registers its editor.
- `ForgeConfigurationLabels`: every `ForgeText` resolved through Tom Core's
  text resources, the English fallback where nothing translates it or no
  bundle is installed; tiles follow `appResourcesRevision`.
  `ForgeConfigurationUiTexts`: the package's own strings.
- `forgeMaterialIconFor` / `ForgeConfigurationIconResolver`: section icons
  as constant `IconData`s, so builds keep shrinking the icon fonts.
- The `[CU` trail (`kConfigurationUiDebug`, switchable at run time).
