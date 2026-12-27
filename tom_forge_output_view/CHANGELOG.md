# Changelog

## 0.3.0

- **Bounded channels, read-only channels, owners' formatting and filters, Copy** (tom_forge forgeoutput1):
  - A channel is shown within its bound, with a line saying from when it holds text and, once older text was dropped, that it was (`views.outputView.holdsFromText`, `holdsFromTrimmedText`). For a `DefaultOutputChannel` the bound is its `maxLines` and `maxBytes` (tom_forge_core 3.3.0).
  - `ForgeOutputPresentation`: a channel that implements it is shown with its owner's formatting and bound (`outputText`), without Clear when `readOnly`, with its own tool-bar controls (`buildToolbar`: filters, *Open log file*), followed through `changes`.
  - Copy of the whole channel (`views.outputView.copyIconButton`).
  - The view binds to the selected channel once instead of on every build, and falls back to the first channel when the selected one is gone.
  - Tests: `test/output_channels_test.dart`, with goldens of a presented channel (`test/goldens/`).

## 0.2.0

- Texts and authorization through Tom Core's text resources (`tom_forge_output_view_en.json`, `tom_forge_output_view_auth.json`): the module's name, the tab title (`groupTitle`), the view's title and empty text read under the module's scope (`ForgeOutputView.textScope`); the channel select and the auto-scroll and Clear buttons are elements of their own, graded below the view's grade (`destructive` on Clear). The output lines are shown as the channel holds them. Hosts construct the module in the scope they mount the package under (Tom Forge: `output`).

## 0.1.0

- `ForgeOutputView`, moved out of `tom_forge_shell` onto the kit, and
  `forgeOutputViewModule()`, the module that contributes it with its placement hint.
