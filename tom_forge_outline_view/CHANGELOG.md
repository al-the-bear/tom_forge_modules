# Changelog

## Unreleased

- **Texts and UI authorization.** No English in the code: every text is
  in `lib/resources/tom_forge_outline_view_en.json`, read under the module's scope (the
  module hands its `textScope` to what it constructs; widgets with fixed
  texts are `tom_flutter_ui` components or read by id), the tab's title is
  the placement hint's `groupTitle` where the package has one.
  `lib/resources/tom_forge_outline_view_auth.json` declares its elements; the view is `views.outlineView`.

## 0.1.0

- `ForgeOutlineView`, moved out of `tom_forge_shell` onto the kit, and
  `forgeOutlineViewModule()`, the module that contributes it with its placement hint.
