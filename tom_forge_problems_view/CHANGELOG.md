# Changelog

## 0.3.0

- **Sources, folding groups and findings that are not in files** (tom_forge forgeproblems1):
  - Each file's findings are grouped by source under it; every group folds on a tap, and one with more than `collapseThreshold` (20) findings starts folded.
  - An info filter (`views.problemsView.infosFilterChip`, which replaces the stacked tool bar's info count) and a source filter: one chip per source present that hides or shows it (`views.problemsView.sourceFilterChip`). A source-less finding's group is *No source*.
  - `ForgeProblemsFilter` (severity mode `ForgeProblemsSeverity`, hidden sources, search) in a `ValueNotifier` the caller may hold (`filter:`); the view follows changes made outside it.
  - `onOpen`, the application's own jump (`openFile` becomes optional); `groupName`, the name a URI is shown under; `positionOf`, a row's position or none. Copy writes a URI that is no file as it is written.
  - Tests: `test/problems_groups_test.dart`, with goldens (`test/goldens/`); the narrow tool-bar test shows every row (`collapseThreshold: 1000`).

## 0.2.0

- Texts and authorization through Tom Core's text resources (`tom_forge_problems_view_en.json`, `tom_forge_problems_view_auth.json`): the module's name, the tab title, the view's title, empty text, the severity filters' counts, the info count, the filter field's hint, the search toggles' tooltips, the truncation line and the Copy entry read under the module's scope (`ForgeProblemsView.textScope`, `ForgeProblemsView.forApi(api, textScope:)`); the filters, the field, the toggles and Copy are elements of their own, graded below the view's grade. The diagnostics' messages are shown as they came. The inline and stacked tool bars share one set of builders. Hosts construct the module in the scope they mount the package under (Tom Forge: `problems`).

## 0.1.0

- `ForgeProblemsView`, moved out of `tom_forge_shell` onto the kit (it opens
  a diagnostic through `ForgeOpenFileAt` instead of the shell's layout
  controller), and `forgeProblemsViewModule()`, the module that contributes
  it with its placement hint.
