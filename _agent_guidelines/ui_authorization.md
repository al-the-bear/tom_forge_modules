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
  - notification actions and Open With are no `ForgeAction`s; the next section covers them.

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
writes no code for it. The ids are built from the ids the module registers its parts with
(`tom_forge_kit`, `forge_element_auth.dart`): the id's words in lowerCamelCase, then the type
suffix (`forgeElementName`).

| Element | Id under the module's scope | `none` | `disabled` | `read` |
| --- | --- | --- | --- | --- |
| View or panel | `views.<name>View` (`forgeViewAuthId`: the last segment of the placement hint's id; the hint's `authId` overrides it) | no tab or section, no entry | its entry is shown inactive under the not-permitted tooltip and cannot be selected (`forgePanelTabNotPermitted`: a tab whose every view is disabled); beside other views of one tab its body is the not-permitted text | the body is built below `ForgeAuthGrade(read)` and narrows its children |
| Editor | `editors.<name>Editor` (`forgeEditorAuthId`: the editor choice's or editor type's id) | left out of Open With; a document only such editors take is refused with a message | listed inactive in Open With under the not-permitted tooltip | opens read-only |
| Configuration tile | `configuration.<name>Panel` (`forgeConfigurationAuthId`: the description's id) | not built | shown, its settings inactive | shown, its settings not editable |
| Section (one tile) | `configuration.<name>Panel.<section>Section` (`forgeSectionAuthId`) | the tile is not built | shown, its settings inactive | shown, its settings not editable |
| Group of a section | `configuration.<name>Panel.<section>Section.<group>Section` (`forgeGroupAuthId`) | left out with its settings | its settings inactive | its settings not editable |
| Setting | `configuration.<name>Panel.<setting><Suffix>` (`forgeSettingAuthId`; the suffix is the control's: `Switch`, `Select`, `Button`, else `Field`) | not shown | its label alone, greyed out, without the value | value shown, not editable |
| Notification action | the action's text id without its key (`save.retryAction.label` gives `save.retryAction`) | not offered | not offered | not offered |

- **Views.** `forgeContributedViews` binds each view a module contributes with a placement hint
  to its module's scope (`forgeBindViewAuth`); `forgeViewAuth(view)` answers the grade. The
  panel shell leaves a `none` view out when it makes the tabs (`forgeContributedPanelTabs`) and
  draws every view body through `forgeViewBody`, which follows the grade on each build. A view
  reads the grade handed to it with `ForgeAuthGrade.of(context)` and narrows its own elements
  with `ForgeAuthGrade.narrow`; a `tom_flutter_ui` component, which grades itself by its own
  element, takes `authorizer: ForgeAuthGrade.authorizer(context)` to be narrowed the same way
  (the views' search boxes do). An application that places a view of its own calls
  `forgeBindViewAuth` itself.
- **Editors.** `ForgeEditorPicker.choicesFor` grades a module's editor choice under the
  module's scope and an editor type under the host's scope (the panel shell: the scope its
  `TomForgeShellModule` is mounted with, since the application registers the types with the
  shell). `ForgeEditorChoices` carries `grades`, `withheld`, `canOpen`, `openable` and
  `isRefused`. Opening goes through `ForgeEditorPicker.runOpen` (the shell's
  `DefaultLayoutController.admitEditor`): refused with the message
  `editors.notPermittedMessage.text` of the host (`forgeEditorNotPermittedMessage`, parameter
  `${name}`; the shell's is in `tom_forge_shell_en.json`) unless the grade shows content. An
  editor keeps the grade it was opened with until it is opened again.
- **Configuration.** `ForgeConfigurationTile` (`tom_configuration_ui`) grades the description,
  its own section, the section's groups and each setting under the scope of the module that
  contributed the description
  (`ForgeConfigurationValues.textScopeOf`). `forgeConfigurationAuthIds(description)` lists what
  a module declares for one description.
- **Notification actions.** `showInformationText`, `showWarningText` and `showErrorText` offer
  only the actions whose grade is `full` (`forgeNotificationActionAuth`). An action worded by a
  literal has no element and is always offered.

### Read-only editors

An editor graded `read` is opened with `ForgeEditor.authorizationReadOnly` set, and the base
class's `capabilities.isReadOnly` reports it. The hosts enforce what they can see:

- `executeAction` and `isActionEnabled` (the kit's and the shell's) refuse every standard
  editing action but copy and select all on such an editor, and the editing actions of its own
  it names in `ForgeEditor.ownEditingActionIds` (`forgeEditorRefuses`), so menus, tool bars and
  shortcuts do not change it;
- the action bar and the menus draw such an action greyed out under the not-permitted tooltip:
  `ForgeActionState.auth` narrows its grade to `read` while the active editor refuses it this
  way (`forgeActionAuthIn`). An editor read-only by itself (a file over the size limit) only
  disables its changing actions;
- no save loop writes it: the save action, save all and auto-save skip it.

An editor's own body is the editor's to lock: it listens to `authorizationReadOnly`, takes no
edit while it is set (typing, its own tool bar and context menu, drag and drop, the edits of
its API), answers `isActionEnabled` false for its own changing actions, and includes the value
in `capabilities.isReadOnly` when it overrides `capabilities`; selecting, copying, finding and
scrolling keep working. These editors do:

- `ForgePlainTextEditor`: its source takes `TomTextFileEditor`'s `readOnly`.
- `ForgeMdEditor` with `ForgeMarkdownFileEditor`: it hands `MdEditor` `readOnly` and the
  not-permitted tooltip as `readOnlyTooltip`, which greys out the formatting tool bar and the
  source pane's undo and redo instead of hiding them.
- `ForgeDartEditor`: it hands `DartCodeEditor` `readOnly`, which closes an open completion and
  lets no key change the code; it names completion in `ownEditingActionIds`, so the action bar
  shows it not permitted.
- `ForgeYamlEditor` with `ForgeYamlFileEditor` and `WebsiteConfigEditor`: it hands
  `YamlSchemaEditor` `readOnly` and the not-permitted tooltip as `readOnlyTooltip`. The tree's
  values and the source take no input, nothing is dragged, undo and redo change nothing, and the
  node actions and context-menu items that add, remove or move nodes are greyed out with the
  tooltip; it names adding and removing keys in `ownEditingActionIds`.
- `ForgeEnvFileEditor`: it hands `TomEnvFileEditor` `readOnly` and the not-permitted tooltip as
  `readOnlyTooltip`. Keys and values take no input but stay selectable, and adding, deleting,
  commenting out and editing an entry are greyed out with the tooltip.
- `ForgeTodoFileEditor`: it hands `TomTodoFileEditor` `readOnly` and the not-permitted tooltip as
  `readOnlyTooltip`. A todo's title, the file's keys and the source take no input but stay
  selectable, the details open read-only, and the status checkbox, adding, reordering, the scope
  and references and the row menu's archive and delete are greyed out with the tooltip; its
  controller refuses every edit while read-only.
- `ForgeOfficeEditor`: it hands the grade to `TomOfficeEditorController.setReadOnly`, the
  controller's own read-only state: a document without unsaved changes is loaded read-only in
  LibreOffice (and loaded for editing again when the grade ends), keyboard input, undo, redo,
  cut, paste and save are refused, the title extension reads `read-only`. A document with
  unsaved changes stays loaded writable in LibreOffice and is held by the controller's guards
  (`isGuardedReadOnly`): besides its input, LibreOffice's dialogs and lists are closed and take
  no input, the commands that open one are refused, find runs in the editor's own find bar, a
  drag that starts on the selection, a selected shape, a cell's fill handle or where LibreOffice's
  pointer is no text pointer is dropped (released in place it goes on as a click), and the
  context-menu entries and ribbon buttons that would change the document or open a dialog are
  greyed out, and LibreOffice's view is set read-only too (`viewReadOnly`, LibreOfficeKit's
  `setViewReadOnly`). What remains: a click on a form field or a content control's check box can
  still toggle it. The guards let a plain click through (placing the cursor, following a link
  and selecting a shape need it), and LibreOffice 26.8.3.1's read-only view refuses typed text
  but not that click (`tom_office_host/_agent_guidelines/build.md`, "What setViewReadOnly
  covers"). Such a change is never saved while the grade lasts, but it is saved once the grade
  ends. This gap is accepted: the tom_forge todo
  `forgero7d_alhi-office-guarded-click-gap-after-view-read-only` decided to leave it, so that
  clicking keeps working fully (`OE-RO-12` keeps the plain click going through). The case needs a
  grade that starts while the document has unsaved changes (or a password or an unwritable file)
  and a document with form check boxes.
- `ForgeZetaOfficeEditor`: it hands the grade to `TomZetaOfficeController.setReadOnly`. The
  document is loaded read-only in ZetaOffice (an open one is loaded again in the page's memory,
  its unsaved changes kept, and loaded for editing again when the grade ends; they are saved
  then): LibreOffice refuses every edit and greys out its editing commands, *Edit Document* is
  taken away (`LockEditDoc`), and the frame's dispatch interceptor refuses Replace and Replace
  All, macros and LibreOffice's own save, so their menu entries are greyed out. Save, undo and
  redo are refused, the title extension reads `ZetaOffice, read-only`. Copying, finding,
  scrolling and zooming keep working. Checked against ZetaOffice 24.2.8 for Writer, Calc and
  Impress by `tom_office_zetaoffice`'s integration test `ZO-IT-3`.
- `ForgePdfEditor` and `ForgePdfJsEditor`: they hand the grade to their controllers'
  `setReadOnly` (`TomPdfEditorController`, `TomPdfJsController`) with the not-permitted tooltip.
  Annotations and form fields take no edit, save, undo and redo are refused, and the tool bar's
  buttons that change the document are greyed out under the tooltip (PDFium: the tools, colours,
  note editing, delete, undo and redo; pdf.js: the components toolbar's tools, undo and redo, and
  pdf.js's own annotation tools in the `integrated` and `full` modes). Unsaved edits stay and are
  saved once the grade ends; paging, zooming, finding, selecting and copying text keep working,
  and *Save as copy* on the read-only bar stays (it writes a new file and changes nothing in the
  document). pdf.js has no read-only state for an open document and leaves form fields editable
  even when started read-only, so its bridge refuses the input itself (editors and tool buttons
  take no pointer, form fields no click, key or inserted text, pdf.js's own undo, redo and delete
  keys are dropped); checked against pdf.js 6.5.438 in each mode by `tom_pdf_pdfjs`'s integration
  tests `PDFJS-MAC-RO-<mode>` (made read-only with an unsaved field value) and
  `PDFJS-MAC-RO2-<mode>` (opened read-only).
- `SpecDocumentEditor` (`tom_specs_editor`): it hands the grade to the shared
  `SpecDocumentController`'s `readOnly` (`tom_specs_document_editor`) and the not-permitted
  tooltip to `SpecDocumentPane`. While it is set the controller refuses every edit, whoever
  makes it — the tree or an agent's tool (`SpecDocumentReadOnlyError`): content values (a
  question's answer included), form fields, headlines, item ids, list items, review entries,
  the Markdown import, undo and redo. Every value, headline and id field takes no input but
  stays selectable and copyable, a code field shows its code read-only, and adding and removing
  items, an enum's dropdown, the structural review controls and *Import md* are greyed out with
  the tooltip. Navigating, searching, validating, exporting and the root navigator keep
  working; its `isActionEnabled` and `executeAction` refuse undo and redo.
- `ForgeWebworkEditor` and `ForgeWebworkSectionEditor` (`tom_webwork_forge`): they hand the
  grade to the session's `WebworkAppState.setReadOnly` (one hold per editor, so a document stays
  read-only while any editor showing it is graded `read`), and Webwork's own read-only switch
  locks the document: the section's body is drawn read-only (a rich-text body takes no input,
  a grid, board, calendar or checklist no edit), the source view applies nothing, a dropped file
  is not added, the frame's category chips lose their add and remove, and the AI and script
  buttons are greyed out. Every `webwork.*` action that changes the document
  (`WebworkAction.changesDocument`: the structure group, a new section, annotating, a sheet's rows
  and columns, a board's and a calendar's commands) is named in `ownEditingActionIds`, so Forge
  greys it out under the not-permitted tooltip, and its context-menu entries give that tooltip as
  their reason; the editor refuses undo, redo, save, cut and paste itself. Navigating, searching,
  selecting and copying (Forge's copy and select all reach a read-only rich-text body) keep
  working, and editing comes back when the grade ends.
- The surface editors, which have no document of text for the host's refusal to protect, draw
  their body through `forgeEditorBody` (`tom_forge_kit`): below
  `ForgeAuthGrade(grade: TomAuthState.read)` while `authorizationReadOnly` is set (narrowing
  their own grade, when they grade themselves), rebuilt when it changes, and what they draw
  narrows its own grade by it (`ForgeAuthGrade.narrow`).
  - `PromptQueueEditor` (`tom_forge_agentic`): the queue's items stay shown and scroll; Send
    next, Retry, Move up, Move down and Remove are greyed out under the not-permitted tooltip
    and do nothing (`PromptQueueView`'s `readOnly` and `readOnlyTooltip`). The queue view has
    no control that adds or edits an item; prompts are added from the chat view's composer,
    which is graded as a view.
  - `PromptTrailEditor` (`tom_forge_agentic`): the trail has no control that changes it (its
    pairs are written by the send coordinator), so it stays as it is: the pairs are shown and
    scroll, and a pair still opens its exchange with selectable request and answer.
  - A view shown in an editor tab (`ForgeViewEditorAdapter`, `tom_forge_shell`): the view is
    drawn through `forgeViewBody`, so its own grade applies as in a panel, and below `read`
    while the tab is read-only by authorization.
  - `PhaseOverviewEditor` and `PhaseSurfaceEditor` (`tom_specs_editor`): their bodies have no
    control that changes anything; they are drawn below `read`.
  - `ConfigListEditor` and `ConfigObjectEditor` (`tom_specs_editor`): the grade is their own
    read-only, which they have for configuration that may not be changed. A list's entries
    stay shown and selectable, their fields take no input, adding and removing are greyed out
    under the not-permitted tooltip; an object's fields take no input; *Open raw file* opens
    the file without writing it first.

### Parts of an owner

Parts of a view, editor or panel that can be shown or disabled on their own (tool-bar buttons,
tabs, side panes, context-menu entries) are declared as children of their owner. An application
can then restrict them, or hide them to customise the tool, through its policy. A part asks
with `textScope.auth('<id>')` and is drawn through `ForgeGraded` (`tom_forge_shared_ui`): not
built for `none`, greyed out and inert under the not-permitted tooltip for `disabled` and
`read`. Tool-bar buttons and context-menu entries are actions and follow the section above;
a tab is its view.

The panel shell's own parts, in `tom_forge_shell_auth.json` under `chrome`:

| Id | Part | Not `full` |
| --- | --- | --- |
| `chrome.menuBarPanel` | the menu bar inside the window (the native macOS menu grades its items as actions only) | `none` removes it, else inert |
| `chrome.actionBarPanel` | the tool bar of the title bar | `none` removes it, else inert |
| `chrome.leftPanel`, `chrome.rightPanel`, `chrome.bottomPanel` | the side panels | `none` hides the panel; `disabled` and `read` are handed to its views, which narrow by them |
| `chrome.statusBarPanel` | the status bar | `none` removes it, else inert |

The chrome's own elements are declared beside them: the menu bar's menus and
entries (`menu.<menu>MenuItem`, `menu.<menu>.<entry>MenuItem`; an entry
that runs an action is narrowed by the action's grade too), the header's
buttons (`header.*`), the tab bar's and panels' menu entries and buttons
(`editorTabs.*`, `panels.*`), the find bar (`find.*`), the dialogs and their
buttons, and the shell's actions (`actions.<name>Action`). Most are
`tom_flutter_ui` components and are graded by Tom Core itself.

The shell also declares its plain text editor (`editors.plaintextEditor`) and the tiles and
settings of its own configuration descriptions. The editor types and external tools an
application registers with the shell are the application's data: they are graded under the
shell's scope (`<shell scope>.editors.<type>Editor`), an application's policy names them
there, and no package declares them, so each has its package default.

## Tests

`test/auth_coverage_test.dart` beside `test/i18n_coverage_test.dart`, with Forge's carriers: an
action's title and a text read in place name the element without its key, an `authId` and a
part graded in place (`textScope.auth`) name it as it is.

```dart
expectAuthCoverage(
  'tom_forge_quick_open',
  carriers: const [
    TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
    TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
    TextIdCarrier.call(r'[tT]extScope\.auth'),
    TextIdCarrier.namedArgument('authId'),
  ],
);
```

The ids of views, editors, tiles and settings are built from data, so no carrier reads them. A
package that contributes them passes them as `usedIds`, computed from its real registrations
(the shell's test: `forgeEditorAuthId` of its plain text type and `forgeConfigurationAuthIds`
of each of its descriptions; a module with views adds `forgeViewAuthId` of each hint id). The
check then holds the declarations to them in both directions.

A package whose code names no interactive element yet passes without an `_auth.json`. A widget
test of a component installs grades with `withAuthGrades` and checks at least one `none`, one
`disabled` and one `read` element. The central enforcement has its own: `element_auth_test.dart`
in `tom_forge_kit` and `tom_forge_shell`, `auth_tiles_test.dart` in `tom_configuration_ui`.

## Applications

Tom Forge ships no `auth_policy.yaml`. As a single-user desktop tool, every element has its
package default. An application built on the kit adds a policy beside its `buildkit.yaml`.
`buildkit :tom-resources` assembles `assets/resources/{app}_auth.json`, and the application
installs `TomCatalogueAuthorizationAdapter` over it before its first widget:

```dart
await forgeInstallAuthorization(
  'assets/resources/my_app_auth.json',
  principal: () => signedIn, // null: nobody signed in, the policy's role `*`
);
```

The single-window example (`tom_forge_single_window_example`) is the model with a policy: a
`viewer` role with `edit: read`, signed in with `--role=viewer`, sees its Save action greyed
out with the not-permitted tooltip (`test/scopes_and_policy_test.dart`). A kit application
without the shell words that tooltip itself (`forgeNotPermittedTooltipText`).

## Not available yet

- An open editor or a tab already made does not follow a grade that changes while it is shown:
  the editor keeps the grade it was opened with, a view's tab stays until the panels are laid
  out again (its body follows at once).
- The packages of the Webwork rework (`tom_forge_core`, `tom_forge_kit`,
  `tom_forge_shared_ui`, `tom_editors_shared`, `tom_configuration_ui`, the file explorer, the
  problems and the output view) declare nothing yet, so their elements have the package
  default (`full`); their migration in the Webwork rework gives them their `_auth.json`.

<!-- markdownlint-disable-file MD013 -->
