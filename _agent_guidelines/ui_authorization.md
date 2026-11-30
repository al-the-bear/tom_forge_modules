# UI authorization in tom_forge_modules

The rules are the workspace guideline `_agent_guidelines/ui_authorization.md`. It covers the
authorization path (the text id under its scope), the per-package `lib/resources/<package>_auth.json`,
how the four grades are presented, the application's policy, the assembly and the coverage check.
This page holds only Forge's own part. Forge's text scope, which carries authorization too, is
described in [i18n.md](i18n.md).

## Asking: `ForgeTextScope.auth`

- `ForgeTextScope.auth(id)` (`tom_forge_kit`) answers the grade of `<scope path>.<id>`, under
  the scope its component was constructed in, the same scope that resolves the component's
  texts. It asks `TomAuthorization.resolveAuth`.
- Inside a widget subtree, `ForgeTextScopeWidget.of(context).auth(id)` does the same.
- A Forge widget that is no `tom_flutter_ui` component asks one of these during build and renders
  the grade as the guideline's section 3 says. `ForgeNotPermitted` (`tom_forge_shared_ui`) puts
  the not-permitted tooltip around a greyed-out element.
- **A refresh.** Grades are read during build. `ForgeAuthorizationBuilder` (`tom_forge_kit`)
  rebuilds its subtree on `TomAuthorization.refresh()`; the panel shell's scaffold listens
  itself, so a sign-in or a reloaded policy shows on the next frame.
- The kit's barrel exports `TomAuthState` and `TomAuthorization`.

## Actions

- **Path:** a `ForgeAction`'s authorization path (`authPath`) is its title's element: the title
  id without its key, under the module's scope. `title: ForgeText.id('actions.saveAction.label')`
  gives `actions.saveAction`. `authId` overrides it, for an action whose title is shared or
  whose label is still a literal. An action with neither (a literal label, a key with an
  English fallback) has no path: nothing grades it, and it is always permitted.
- **One helper, `forgeActionAuth(action)`,** resolves the path through the action's text
  resolver (the module's scope: `forgeModuleActions` binds a module's actions to it, an
  `authId`-only action included), so the grade comes from the same scope as the label. It is
  the only way Forge asks about an action. `forgeActionListed(action)` (visible and not `none`)
  and `forgeActionPermitted(action)` (`full`) are what a presenting element tests;
  `ForgeActionState` carries `auth`, `visible`, `enabled` and `notPermitted` for the kit's
  models.
- **Presented** through it:
  - the shell's menu bar (the native macOS menu too) and the context menus;
  - tool bars: the action bar, the header buttons of a panel and of an editor tab;
  - the command palette and the command mode of quick open;
  - shortcut hints: quick open's chord completions, the chord overlay, the shortcut menu;
  - notification actions and Open With are no `ForgeAction`s; they follow with the views and
    editors.

  `none` is not listed. `disabled` and `read` are greyed out with the not-permitted tooltip
  (`forgeNotPermittedTooltip()`; a native menu disables the item without a tooltip). `full` is
  normal.
- **The tooltip's text** is `actions.notPermittedTooltip.tooltip` (`forgeNotPermittedTooltipId`)
  of the host that draws the actions: the panel shell's is in `tom_forge_shell_en.json`, and
  its module installs it (`forgeNotPermittedTooltipText`) when it is activated. A kit
  application without the shell installs its own; without one the id is read under the root
  scope.
- **Run** through it: `executeAction` (the kit's and the shell's, wildcard ids and standard
  editing actions included) and with it every shortcut, the context-menu entries and the header
  buttons refuse an action that is not `full` (`forgeActionMayRun`). The refusal goes to the
  trail `[FA]` switched on with `kForgeActionAuthDebug` ([debug_mode.md](debug_mode.md)), with
  no message to the user.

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

`test/auth_coverage_test.dart` beside `test/i18n_coverage_test.dart`, with Forge's carriers: an
action's title and a text read in place name the element without its key, an `authId` names it
as it is.

```dart
expectAuthCoverage(
  'tom_forge_quick_open',
  carriers: const [
    TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
    TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
    TextIdCarrier.namedArgument('authId'),
  ],
);
```

A package whose code names no interactive element yet passes without an `_auth.json`. A widget
test of a component installs grades with `withAuthGrades` and checks at least one `none`, one
`disabled` and one `read` element.

## Applications

Tom Forge ships no `auth_policy.yaml`. As a single-user desktop tool, every element has its
package default. An application built on the kit adds a policy beside its `buildkit.yaml`.
`buildkit :tom-resources` assembles `assets/resources/{app}_auth.json`, and the application
installs `TomCatalogueAuthorizationAdapter` before its first widget.

## Not available yet

- Views, editors, configuration tiles and settings are not graded yet (the table above); until
  then they are `full`. The workspace guideline's section 10 names the todo.
- No action of this repository has a `ForgeText.id` title or an `authId` yet, so every action
  is `full`. The packages' migrations give them their ids and their `_auth.json` entries.

<!-- markdownlint-disable-file MD013 -->
