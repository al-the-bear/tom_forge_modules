# Changelog

## Unreleased

- A match's path is relative to the workspace root on Windows too
  (`forgeSearchRelativePath` compares both as URI paths).

- **Texts and UI authorization.** No English in the code: every text is
  in `lib/resources/tom_forge_search_view_en.json`, read under the module's scope (the
  module hands its `textScope` to what it constructs; widgets with fixed
  texts are `tom_flutter_ui` components or read by id), the tab's title is
  the placement hint's `groupTitle` where the package has one.
  `lib/resources/tom_forge_search_view_auth.json` declares its elements; its query field and toggles (`search.*`) are graded.

## 0.1.0

- `ForgeSearchView`, moved out of `tom_forge_shell` onto the kit (it opens a
  match through `ForgeOpenFileAt` and records its query in a
  `ForgeSearchQueryState` instead of the shell's layout controller and
  state), and `forgeSearchViewModule()`, the module that contributes it with
  its placement hint.
