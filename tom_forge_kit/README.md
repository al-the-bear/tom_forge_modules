# Tom Forge Kit

The layout-free part of Forge: what a component sees and what a module
contributes, with **no widgets and no layout of its own**. An application
places its editors as it decides; the panel shell (`tom_forge_shell`) is one
such application and is built on this package.

## The layers

| Layer | Package | What it holds |
| --- | --- | --- |
| Core | `tom_forge_core` | Service contracts and their defaults (output, diagnostics, configuration, notifications, progress, search, undo), events, diagnostics |
| **Kit** | `tom_forge_kit` | Components, editors and modules; actions, shortcuts, context-menu entries and status items as data; the kit API, the editor host port, the state-store port; the default services |
| Look | `tom_forge_shared_ui` | Theme tokens and one rendering of the kit's models (no layout); an application may draw them itself |
| Panel shell | `tom_forge_shell` | The scaffold, panels, editor tabs, menus, configuration; the views, quick open and the command palette it shows are packages of their own on the kit; re-exports the kit |

## `ForgeKitApi`

The API a component sees, handed to a module in `ForgeKitModule.activate`:
the observable `state` (`ForgeKitState`: focus, open and active editors,
unsaved work, diagnostics), the services (`fileSystem`, `output`,
`diagnostics`, `config`, `notifications`, `progress`, `dialogs`, `clipboard`,
`storage`, `undoManager`, `fileDecorations`, `outline`, `search`,
`actionRegistry`, `shortcuts`, `workspaceState`, `contextMenus`), the actions
(`executeAction`, `isActionEnabled`, `undo`, `redo`), the editor settings, and
`openFile`, which asks the modules first (`ForgeKitModule.openUri`) and then
the editor host, and `handOnUri(from, uri)`: a module that claimed a file it
does not open after all (a container it cannot show) hands it on to the
modules registered after it; the host's own text read never takes it.

`DefaultKitApi` is the API of a host that is not the panel shell: the default
services around the host's editor host, state store and file system, with a
`DefaultKitState` the host feeds (editors shown, closed, focused).

## `ForgeEditorHost`

Where editors appear is the application's decision, never the kit's. The kit
asks through this port: `showEditor`, `closeEditor`, `bringToFront`, and
`openEditorFor(uri)`, with which the application chooses the editor for a
resource and where it goes. The panel shell implements it with its editor tabs
(`ForgeTabEditorHost`).

`showEditor`, `openEditorFor` and `ForgeKitApi.openFile` take a placement
hint (`placement:`): an opaque value the application recorded or understands
— the `placement` a `ForgeNavigationLocation` carries is one — which the kit
passes through unread (`DefaultKitApi.openFile` hands it to `openEditorFor`).
The application interprets it (the panel shell: the index of a middle panel)
and places the editor as it decides when it is null or one it does not
understand. It names no panel, tab or window.

## Editor types

`ForgeKitEditorType` is one kind of editor an application opens files with by
extension or content type: an id (what the editor answers as `ForgeEditorOfType.editorTypeId`),
a name, description and optional icon for **Open With**, the extensions and
the content types (MIME types, `text/*` for a family) it opens by default, and
a factory taking a `ForgeKitEditorRequest` — the file, its content, the
module, the application's `ForgeKitApi`, its file system and an opaque `host`
value (the panel shell: its layout controller). It names no panel, tab or
window. Its name and purpose are `ForgeText`s of its package, read
(`labelText`, `descriptionText`) in the scope the type was constructed in
(`textScope`), where it is also graded (`editors.<name>Editor`) and its
configuration description is read (`forgeEditorTypeTextScopes`). The editor
adapters export functions that make theirs in the scope they are called in
(`forgeMarkdownEditorType()` in `tom_forge_md_editor`, `forgeDartEditorType()`
in `tom_forge_dart_editor`, `forgeYamlEditorType()` in
`tom_forge_yaml_editor`); an application calls them in the scopes it mounts the
packages under, and the panel shell takes the types through
`ForgeShellComponents.editorTypes`.

## Choosing the editor

`ForgeEditorPicker` (`ForgeKitApi.editorPicker`) is the model behind **Open
With**, with no widget, panel, tab or window in it: an application draws it as
it decides.

- **The item.** A `ForgeContentItem` is a URI with an optional content type
  (MIME, normalized: lower case, no parameters): a file, or content that is
  not one (a Webwork section, whose kind is its body type).
- **The choices.** `choicesFor(item)` gathers, each id once, the first kept:
  every module's (`ForgeKitModule.editorChoicesForContent`: by default the
  `editorChoicesFor(uri)` choices followed by the `contentTypeEditorChoices`
  whose `ForgeKitEditorChoice.contentTypes` accept the item's type), every
  editor type that opens the item by extension or content type, and the
  host's own (the panel shell: the editors already open on the file). When
  nothing takes the item, the application's `fallback` choice is the only one
  (`isFallback`). The answer, `ForgeEditorChoices`, marks the default
  (`defaultChoice`, `isDefault`, `defaultScope`, `storedDefaultId`) and names
  the editor it opens in without asking (`preferred`).
- **Opening.** `openOnce(item, choice)` opens the item in the choice and
  leaves the default; `open(item)` opens it in the default, else the only or
  first choice.
- **Defaults.** Looked up by content type first when the item has one and a
  default is set for it, else by extension. `setDefault(item, choice)` and
  `clearDefault(item)` write by content type when the item has one, else by
  extension, or by the `ForgeEditorDefaultScope` given. They are kept in a
  `ForgeEditorDefaults`; `ForgeKitPreferences` is one: by extension under
  `forge.files.typeDefaults` (the file-type defaults as they always were,
  `.md` → editor id, so existing defaults keep working and
  `ForgeKitApi.setFileTypeDefault` writes the same map), by content type
  under `forge.files.contentTypeDefaults` (`text/markdown` → editor id), both
  JSON maps. `defaultsChanged` notifies.

**The menu.** `forgeOpenWithMenuEntry(picker, choices)` is the **Open With ▸**
context-menu entry as data (`ForgeContextMenuEntry` with `children`), null
when the item has fewer than two editors: the editors, a click opening the
item once (`openOnce`, or the application's `open:`, e.g. in a given panel),
the default checked and labelled `(default for .md)`; then **Set default for
.md ▸** (the content type when the default is kept by it), whose checked entry
is the default and whose others move the default there without opening
anything. `tom_forge_shared_ui` draws its submenus; the file explorer and the
panel shell's editor tabs offer it.

`DefaultKitApi` offers the registered modules' choices and its `editorTypes`
(an editor type's choice reads the file from the file system, makes the
editor and shows it through the editor host; `openWithEditorType` does it
directly), with `fallbackEditor` as the fallback. The panel shell's
`DefaultShellApi` answers a `ForgeShellEditorPicker`, whose choices are its
own `ForgeEditorChoice`s.

## File kinds

`ForgeKitFileKind` is one kind of file a module opens over a
`ForgeFileSession` (`tom_file_session`, re-exported): an id (the **Open With**
choice's, the key a host's replacement editor is given under), a label and an
icon for **Open With**, the file extensions it takes and a factory taking a
`ForgeFileKindRequest` — the session, the module and the application's
`ForgeKitApi`. The application keeps the kinds it takes in a
`ForgeFileKindRegistry` (asked in order, the first match taking the file; a
kind registered again under its id replaces the old one in place) and hands it
to its file module; nothing registers itself on import. The Markdown and YAML
adapters export functions that make theirs in the scope they are called in
(`forgeMarkdownFileKind()`, `forgeYamlFileKind()`); a kind's name is read
there (`labelText`).

`ForgeSessionFile` binds an editor's controller, which keeps the one history,
to its session, which carries the bytes (the kit re-exports it from
`tom_file_session_ui`, the one implementation `tom_file_editors` uses too): loaded once, `\n` line endings in the
editor and CRLF kept on save, a save that checks the disk first (`canSave`,
`save`, `keepMine`, `takeTheirs`, `replaceWith`). `tom_forge_shared_ui`'s
`ForgeSessionFileFrame` draws its state.

An editor reaches the application through the API it is given, or the one its
module was activated with: `forgeKitApiOf(module)` answers it for a module
that implements `ForgeKitApiProvider` (the panel shell's own module does).

## `ForgeStateStore`

Keyed documents the host persists — the workspace state, the layouts an
application keeps, the preferences — through one interface the host
implements: `read`, `write` (atomic per key, `null` removes), `keys` and
`flushed`. The kit brings two, and `tom_forge_kit_preferences` a third:

| Store | For | Keys and values |
| --- | --- | --- |
| `ForgeMemoryStateStore` | the preferences (default, for the run), tests, hosts that persist elsewhere (`initial:`, `snapshot()`) | any key; documents copied as JSON |
| `ForgeSharedPreferencesStateStore` (`tom_forge_kit_preferences`) | the preferences of an application that keeps them with shared_preferences (the panel shell's default) | the `forge.*` shared_preferences keys, each value stored by its type (bool, int, double, String, `List<String>` natively; maps and other lists as JSON text) |
| `ForgeFileStateStore` | the workspace state (default) | the path under the workspace's `.forge/`; `.json` keys as two-space-indented JSON, other keys as text; atomic writes in order per file |

`ForgeKitPreferences` (and the panel shell's `ForgePreferencesService`) and
`DefaultWorkspaceStateManager` read and write only through a store, under one
rule: **written once per gesture, never before the start's restore**. The
writes of one key within a microtask become one store write of the last value
(`ForgeCoalescedStateWriter`), and nothing is written until `load()` /
`initialize()` has finished; a value set before that stays in memory only and
is dropped by the restore. `DefaultKitApi` puts the preferences and the
workspace state in the store the host gives it (`restore()` at the start,
`flushed()` to wait for the writes).

The kit runs on the web, iOS, Android and the desktop: nothing in it imports
`dart:io`. `example/` is a minimal application over `DefaultKitApi` that is
built for all four.

## What an element draws

Every UI element is a model here and a widget elsewhere: the kit says what
an element shows, `tom_forge_shared_ui` draws it one way, and an application
may draw it its own way or leave it out. The models are pure data, read from
the kit at the moment they are built:

| Model | What it holds |
| --- | --- |
| `ForgeActionState` | One action as an element shows it: label, icon, bound key (`⌘C`), group, whether it can run (`forgeActionEnabled`: a standard editing action by the active editor's state snapshot, any other by its own `isEnabled`) and whether it is shown |
| `ForgeActionBarModel` | Which actions a bar shows: `ForgeActionBarSection`s of action ids; `resolve(api)` gives their states, unknown and invisible ones left out |
| `ForgeMenuModel` | The visible actions of one `ForgeMenuLocation` (File, Edit, ...) by group, ordered by priority, with `ForgeMenuSeparatorEntry` between groups; `title` |
| `ForgeCommandListModel` | Every visible action by label, narrowed by a query (label or id, any case) |
| `ForgeKitStatusItem` | A status item: text, icon, tooltip, alignment, priority, tap, and `isActive(state)` |
| `ForgeContextMenuEntry`, `ForgeQuickPickItem` | The context-menu entries `contextMenus.entriesFor` resolves; the items of `dialogs.showQuickPick` (from `tom_forge_core`) |

## Routing to the active editor

`installForgeStandardEditingActions(api)` registers the standard editing
actions (cut, copy, paste, select all, undo, redo and the line actions) and
binds their default keys once, so one binding table routes them through
`executeAction` to the active editor; `forgeActionIdForKey(shortcuts, key)`
names the action of a pressed key (the platform's alternate keys included);
`forgeFindActionId` is Find. A widget showing an editor reports it to a state
that is a `ForgeEditorStateSink` (`DefaultKitState` is one). The panel shell
and `tom_forge_shared_ui`'s `ForgeEditorSurface` both route through these.

## Modules and their extras

`ForgeKitModule` is the module contract without layout. What an application
offers beyond it (the panel shell's settings sections, status items, external
tools) a module hands over as `ForgeModuleExtra`s, which the application
reads as it decides (`module.extras`). The kit defines these kinds:
`ForgeKitStatusItemsExtra` (status items as `ForgeKitStatusItem` data),
`ForgeViewContributionsExtra` (where the module's views go) and
`ForgeExternalToolsExtra` (the external tools the module uses, LibreOffice
for one: `ForgeExternalTool` descriptors with their detection, `check` and
`autoDetect` answering `ForgeToolCopy`s, the path setting
`forge.tools.<id>.path`, and `buildHelp`, the help a row shows while the copy
is not usable — LibreOffice's install help — which the panel shell shows as
rows of its *External Tools* section) and `ForgeFileSystemsExtra` (file
systems the module contributes beside the application's own: a file the
application's file system does not hold, such as a document's attached office
file, opens in an editor that asks `forgeFileSystemFor(api, uri)` for the
file system holding it); the others are the application's.

## Configuration descriptions and their values

Every component with options describes them (`tom_forge_core`'s
`ForgeConfigurationDescription`); its module hands the descriptions over as a
`ForgeConfigurationDescriptionsExtra`, and `forgeConfigurationDescriptionsOf(api)`
(or `forgeConfigurationDescriptions(registry)`, with the module of each)
collects them from every registered module, the first description of an id
winning. `ForgeConfigurationValues` keeps their values through the
state-store port, under the store's rule (restore with `load()`, then one
write per gesture): `valueOf` answers the stored value when it is valid,
else the default, and reports a refused stored value (`problems`,
`onProblem`); `set` validates and writes, answering why when it refuses;
`reset` removes the stored value; `listenable`, `changes` and the notifier
announce changes; settings stored at a path share one document.

A setting whose storage names a binding (`ForgeSettingStorage(key, binding:
'yaml')`) is kept in the `ForgeSettingBinding` the application passes
(`bindings:` or `addBinding`) — a configuration file of its own, a service
that owns its values — read at `load`, written per gesture, and read again
when the binding's `watch` reports a key. A setting's companions (a key
binding table's deleted bindings) are kept beside it, and `reset` clears
them too.

The behaviour the settings name comes from the `hooks` registry, filled by
the application and by modules (`ForgeConfigurationHooksExtra`,
`forgeConfigurationHooksOf(api)`): `runAction`, `startFlow`,
`checkToolPath` / `detectToolPath`, `choicesFor`, `statusOf` /
`watchStatus`, `catalogueOf` and `keyBindingRows` run them with the setting's
context and answer a missing or failing hook as a failure. A `visibleWhen` /
`enabledWhen` answered by a hook (`ForgeSettingCondition.hook`) is asked of
its `ForgeSettingConditionProvider` by `isVisible` / `isEnabled` (a missing
or throwing provider does not hold); the service follows the provider's
`changes` and notifies its listeners, so the tiles follow the fact.
`adviceFor(setting, draft, key:)` asks the setting's advisor about a value
being typed (none for a missing or throwing advisor; it never refuses or
writes). Set
`kConfigurationValuesDebug` for the `[CV …]` trail of reads, writes, binding
changes and hook runs.

How the sections are shown is the application's decision;
`tom_configuration_ui` draws each as a tile.

## A right panel shared by areas

An application with **areas** (its own sections, each with its own left and
middle content) may keep one right panel across them: `ForgeRightPanelModel`
holds the **global tabs** that are always there (notifications, results,
messaging) and the tabs an area adds (`setAreaTabs(areaId, tabs)`), shown
after the global ones only while that area is active (`activateArea(areaId)`,
null for none). A tab (`ForgeRightPanelTab`: id, title, icon) holds
subpanels (`ForgeRightPanelSubpanel`: an id and a `ForgeView`) that open and
close as accordion sections, or one `view` that fills it (an application's
own arrangement, such as a harmonium); a tab's own `badge` (a
`ValueListenable<int>`, e.g. an unread count) is shown before the arrivals
count.

- **Badges.** `notifyArrival(tabId)` on a global tab while an area's tab is
  in front counts on that tab's `badge(tabId)` until it is brought to front
  (`bringToFront`), so nothing arriving there is missed.
- **The layout per area.** The tab in front, the open subpanels and their
  sizes are kept per area (and once for no area). The first time an area is
  activated its tabs stay behind and their subpanels are closed, while the
  global tabs keep what they showed; after that the area gets its own layout
  back.
- **Persistence.** With a `ForgeStateStore` the layouts are written under
  `forge.rightPanel.layouts` (or the `storeKey` given) through a
  `ForgeCoalescedStateWriter`, once `restore()` has read them back. Which
  area is active is the application's to keep.

The model names no application. `ForgeRightPanel` (tom_forge_shared_ui)
draws it; the kit's `example/` shows a global Notifications tab and a Review
tab added by a Review area.

## Contributed views

A module lists its views in `ForgeKitModule.views` and gives each a
**placement hint** (`ForgeViewPlacementHint`) in a
`ForgeViewContributionsExtra`: a stable id (`forge.view.outline`), what the
view is for (`ForgeViewRole.navigation` — finding and choosing what to work
on —, `details` — about what the user works on now —, `messages` — what the
application reports), the group it is shown with (with the group's icon)
and an order. Like an editor's placement hint it names no panel, tab or
window: the application maps it to its layout (the panel shell: navigation
left, details right, messages bottom, a tab per group), or places the view
as it likes, or leaves it out. `forgeContributedViews(registry)` answers every
view of every registered module with its hint (null when the module gives
none), and `forgeContributedViewById(registry, id)` finds one. The views
that are packages of their own export their module (`forgeFileExplorerModule()`
in `tom_forge_file_explorer`, `forgeSearchViewModule()` in
`tom_forge_search_view`, `forgeProblemsViewModule()` in
`tom_forge_problems_view`, `forgeOutlineViewModule()`
in `tom_forge_outline_view`, `forgeOutputViewModule()` in
`tom_forge_output_view`, `forgeRevisionViewModule()` in
`tom_forge_revision_view`).

Small ports serve such views; a view asks whether the application's API or
state is one and does without otherwise:

- `ForgeActiveEditorListenable` (a state that reports every change of its
  active editor; `DefaultKitState` and the panel shell's state are ones);
- `ForgeRevisionRestorer` (an API that restores a file from a saved
  revision; the panel shell's is one);
- `ForgeFileNavigator` (an API that opens a file at a line and column, the
  way the application opens what the user picks; the panel shell's is one):
  `forgeOpenFileAtOf(api)` answers a `ForgeOpenFileAt` that uses it, else
  `ForgeKitApi.openFile`;
- `ForgeExplorerSelection` (a state that keeps the file explorer's selection
  and hovered row, through which the application reveals a file),
  `ForgeSearchQueryState` (a state that records the Search view's query) and
  `ForgeWorkspaceRoot` (a state that knows the workspace folder); the panel
  shell's state is all three.

A module that needs nothing of a host beyond this contract is a
`ForgeKitModule` and runs in any application on the kit: `DefaultKitApi`
registers it (`registerModule`), and so does the panel shell
(`DefaultShellApi.registerModule`), which reads its extras for its status bar
and places its editors. `ForgeKitModuleRegistry.allKitModules` answers every
registered module, whatever the host's own module type (`allModules` may
narrow to it).

License: BSD-3-Clause.
