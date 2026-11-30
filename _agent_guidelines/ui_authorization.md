# UI authorization in tom_forge_modules

The rules are the workspace guideline `_agent_guidelines/ui_authorization.md`. It covers the
authorization path (the text id under its scope), the per-package `lib/resources/<package>_auth.json`,
how the four grades are presented, the application's policy, the assembly and the coverage check.
This page holds only Forge's own part. Forge's text scope, which carries authorization too, is
described in [i18n.md](i18n.md).

## Asking: `ForgeTextScope.auth`

- `ForgeTextScope.auth(id)` answers the grade of `<scope path>.<id>`, under the scope its
  component was constructed in, the same scope that resolves the component's texts.
- Inside a widget subtree, `ForgeTextScopeWidget.of(context).auth(id)` does the same.
- A Forge widget that is no `tom_flutter_ui` component asks one of these during build and renders
  the grade as the guideline's section 3 says.

## Actions

- **Path:** a `ForgeAction`'s authorization path is its title's element: the title id without its
  key, under the module's scope. `title: ForgeText.id('actions.saveAction.label')` gives
  `actions.saveAction`. `authId` overrides it for an action whose title is shared.
- **One helper, `forgeActionAuth(action)`,** resolves through the action's text resolver, so the
  grade comes from the same scope as the label. It is the only way Forge asks about an action.
- **Presented** through it:
  - the menu bar and the context menus;
  - tool bars;
  - the command palette and the command mode of quick open;
  - shortcut hints;
  - Open With actions;
  - notification actions.

  `none` is not listed. `disabled` and `read` are greyed out with the shell's "not permitted"
  tooltip. `full` is normal.
- **Run** through it: `executeAction` and the shortcut dispatch refuse an action that is not
  `full`. The refusal goes to the debug trail ([debug_mode.md](debug_mode.md)), with no message to
  the user.

## Elements the shell enforces centrally

A module declares these in its `_auth.json`. The shell and the kit present them, and the module
writes no code for it.

| Element | Id under the module's scope | `none` | `disabled` | `read` |
| --- | --- | --- | --- | --- |
| View or panel | `views.<viewId>View` | view and activity-bar entry removed | entry shown inactive | the view gets the grade and narrows its children |
| Editor | `editors.<editorId>Editor` | left out of Open With; a document only it opens is refused with a message | inactive in Open With | opens read-only (`EditorCapabilities.isReadOnly`) |
| Configuration tile | `configuration.<descriptionId>Panel` | not shown | shown inactive | shown, not editable |
| Setting | `configuration.<descriptionId>Panel.<settingKey><Suffix>` | not shown | inactive, value hidden | value shown, not editable |

Parts of a view, editor or panel that can be shown or disabled on their own (tool-bar buttons,
tabs, side panes, context-menu entries) are declared as children of their owner. An application
can then restrict them, or hide them to customise the tool, through its policy.

## Tests

`test/auth_coverage_test.dart` beside `test/i18n_coverage_test.dart`, with the same carriers
plus Forge's action titles:

```dart
expectAuthCoverage('tom_forge_quick_open', carriers: forgeAuthCarriers);
```

A widget test of a component installs grades with `withAuthGrades` and checks at least one
`none`, one `disabled` and one `read` element.

## Applications

Tom Forge ships no `auth_policy.yaml`. As a single-user desktop tool, every element has its
package default. An application built on the kit adds a policy beside its `buildkit.yaml`.
`buildkit :tom-resources` assembles `assets/resources/{app}_auth.json`, and the application
installs `TomCatalogueAuthorizationAdapter` before its first widget.

## Not available yet

Nothing on this page is built yet. Until it is, every Forge element is `full`. The missing parts
and their todos are listed in the workspace guideline's section 10.

<!-- markdownlint-disable-file MD013 -->
