# Changelog

## 0.2.0

- Texts and authorization through Tom Core's text resources (`tom_forge_problems_view_en.json`, `tom_forge_problems_view_auth.json`): the module's name, the tab title, the view's title, empty text, the severity filters' counts, the info count, the filter field's hint, the search toggles' tooltips, the truncation line and the Copy entry read under the module's scope (`ForgeProblemsView.textScope`, `ForgeProblemsView.forApi(api, textScope:)`); the filters, the field, the toggles and Copy are elements of their own, graded below the view's grade. The diagnostics' messages are shown as they came. The inline and stacked tool bars share one set of builders. Hosts construct the module in the scope they mount the package under (Tom Forge: `problems`).

## 0.1.0

- `ForgeProblemsView`, moved out of `tom_forge_shell` onto the kit (it opens
  a diagnostic through `ForgeOpenFileAt` instead of the shell's layout
  controller), and `forgeProblemsViewModule()`, the module that contributes
  it with its placement hint.
