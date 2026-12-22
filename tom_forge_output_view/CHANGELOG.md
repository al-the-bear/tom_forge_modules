# Changelog

## 0.2.0

- Texts and authorization through Tom Core's text resources (`tom_forge_output_view_en.json`, `tom_forge_output_view_auth.json`): the module's name, the tab title (`groupTitle`), the view's title and empty text read under the module's scope (`ForgeOutputView.textScope`); the channel select and the auto-scroll and Clear buttons are elements of their own, graded below the view's grade (`destructive` on Clear). The output lines are shown as the channel holds them. Hosts construct the module in the scope they mount the package under (Tom Forge: `output`).

## 0.1.0

- `ForgeOutputView`, moved out of `tom_forge_shell` onto the kit, and
  `forgeOutputViewModule()`, the module that contributes it with its placement hint.
