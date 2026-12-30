# Changelog

## Unreleased

- `ForgeKitApi.handOnUri(from, uri)` and `forgeHandOnUri`: a module that claimed a file in `openUri` and finds it cannot open it hands it on to the modules registered after it, so every editor the composition has stays offered (the single-section documents module hands a document of several sections to Webwork's in Webforge); `DefaultKitApi` and the panel shell implement it (tom_forge forgeadapt2).
- `ForgeFileSystemsExtra` and `forgeFileSystemFor(api, uri)`: file systems a module contributes beside the application's own, and the one holding a URI (the application's first). Forge's office and PDF modules ask it for their storage hook, so a file another application on the kit keeps — a Webwork document's file section in Webforge (webwork 07_woneb15) — opens in them.
- The output types travel with the kit: `OutputMessageType` (part of `ForgeOutputChannel`'s signature, so a kit user can implement a channel), `ForgeOutputBound`, `ForgeOutputText`, `forgeBoundedOutput` and `forgeOutputLineBytes` (tom_forge forgeoutput1).
- `ForgeConfigurationValues.adviceFor(setting, draft, key:)`: what the setting's advisor (`ForgeSetting.advisor`) says about a value being typed; null when it names none, the advisor is missing or throws, or it has nothing to say; never refuses or writes (tom_forge cfgadvice1).
- `ForgeConfigurationValues.isVisible` / `isEnabled` answer a condition the application answers (`ForgeSettingCondition.hook`) through its `ForgeSettingConditionProvider` in `hooks`: false when no provider has the id or it throws; the provider's `changes` are followed from the first question on and notify the service's listeners, so the configuration tiles show, hide, enable and disable the setting as the fact changes (tom_forge cfgcondhook1).
- `ForgeRightPanelTab.view`: a view that fills the tab instead of subpanels; `ForgeRightPanelTab.badge`, the tab's own count, which `ForgeRightPanelModel.badge` reads first (webwork 06_woneb5).
- `forgeActionAuth` grades an action whose title is a library's text (`ForgeText.library`) at the root, where its key already names the library, instead of under the action's scope, where the path doubled and nothing graded it (webwork 06_woneb14).

- `package:tom_forge_kit/editor_state.dart` exports `EditorStateSnapshot` and `StandardEditingActions`, the types of `ForgeEditor`'s state and standard editing actions: a package implements an editor without taking `tom_editors_shared` itself (webwork 06_woneb14).

- `DefaultKitState` ignores an editor's report (opened, closed, active, focused) after it was disposed: an editor surface unmounted after its kit no longer adds to a closed stream (webwork 06_woneb14).

- `ForgeRightPanelModel.restore` does nothing more once the model was
  disposed while it read: an application closed during its start no longer
  meets a notification of a disposed model.

## 0.2.0

- **Texts in the package's resource file** (webwork 05d_woneb4):
  `lib/resources/tom_forge_kit_en.json`, read at the root under
  `tom_forge_kit` (`ForgeKitText`, `forgeKitWords`): the menus' titles
  (`forgeMenuTitle`), the Open With entries, the modified-file tooltip, the
  key bindings' contexts, the application owner's name, the shell's output
  channel and module failure messages, and the editors' shared text
  settings (`ForgeEditorSettings.textGroups`, now
  `textSettings.<setting><control>`). No English fallback is left.
- `ForgeTextScope.library(package)`: a widget library's text scope at the
  root, under its package name.
- `ForgeTextScope.resolve` reads a `ForgeText.library` at the root whatever
  its scope; `forgeNotificationActionAuth` grades one there.
- Re-exports `ForgeProgressPhase`. Coverage tests; a
  `test/flutter_test_config.dart` installs the kit libraries' texts.

- **No preferences plugin**: `ForgeSharedPreferencesStateStore` moved to the
  package `tom_forge_kit_preferences`, and the kit no longer depends on
  `shared_preferences`. Without a store, `ForgeKitPreferences` (and so
  `DefaultKitApi`) keeps the preferences in a `ForgeMemoryStateStore` for the
  run; an application that keeps them across starts gives its store (the
  panel shell gives the shared_preferences store, under the same `forge.*`
  keys). An application that only uses kit components carries no
  preferences plugin.
- **On the kernel's base**: the kit takes `tom_core_kernel_base` (1.2.0)
  instead of `tom_core_kernel`; the authorization catalogue
  (`TomCatalogueAuthorization`, its adapter and exception) is in the base
  now, with the scopes, text resources and authorization types the kit
  already used. The full kernel's crypto (`tom_crypto`, `pointycastle`,
  `asn1lib`, `dart_jsonwebtoken`) is no longer in the closure of the kit or
  of what is built on it alone (`tom_configuration_ui`).
- `ForgeRightPanelModel`: a right panel shared by an application's areas —
  global tabs, tabs an area adds while it is active, badges on the global
  tabs for what arrives while an area's tab is in front, the tab in front,
  open subpanels and sizes kept per area (an area's tabs and subpanels start
  collapsed the first time it opens), persisted through a `ForgeStateStore`
  (`ForgeRightPanelTab`, `ForgeRightPanelSubpanel`, `ForgeRightPanelLayout`).
  The example app shows it.
- `forgeEditorBody(editor, build, grade:)`: a surface editor's body as
  `forgeGradedBody` of its grade, narrowed to `read` while the editor's
  `authorizationReadOnly` is set and rebuilt when that changes.
- `ForgeEditor.ownEditingActionIds`: an editor names its own actions that
  change its document; `forgeEditorRefuses` refuses them like the standard
  changing actions while the editor is read-only by authorization, so the
  kit's and the shell's `executeAction` / `isActionEnabled` refuse them and
  the action bar shows them not permitted.
- `forgeActionAuthIn(api, action)`: an action's grade in the kit now — its
  own, narrowed to `read` for a standard editing action the active editor
  refuses because authorization lets the user only read it.
  `ForgeActionState.auth` takes it, so the action bar and the menus draw
  such an action greyed out under the not-permitted tooltip.
- `ForgeAuthGrade.authorizer(context)`: the owner's grade as the `authorizer`
  of a `tom_flutter_ui` component, which grades itself by its own element;
  it narrows that grade by the owner above, so a field in a read-only view
  takes no input. The views' hint-only search boxes use it.
- **`ForgeTextScope` is a thin layer over Tom Core's `TomTexts`.** It holds
  a `TomTexts` of its scope (`texts`), which builds the paths, looks the
  texts up and renders them; `scope`, `path` and `pathOf` read it, and a
  count text is read through it (`texts.count(id, n)`). Forge's own parts
  stay: `ForgeText` parameters, literals, the fallback form, `auth`, and
  showing the fallback or path while no texts are installed. Two
  corrections: a `ForgeText.id` is read under its scope only (it no longer
  falls back to the same id at the root, which hid a component constructed
  outside its package's scope), and a fallback-form key found alone anchors
  its relative imports at its own key instead of the scoped path.
- `forgeInstallAuthorization(asset, {bundle, principal})`: loads an
  application's assembled authorization file (`buildkit :tom-resources`) and
  installs Tom Core's catalogue adapter over it, before the first widget, as
  `forgeInstallTextResources` does for the texts.
- `forgeGradedBody(context, grade, build)`: a component's body at a grade
  (nothing for none, the inactive not-permitted placeholder when it shows no
  content, the body below a `ForgeAuthGrade` otherwise); `forgeViewBody`
  draws a view through it, and an editor that grades itself uses it.
- `ForgeKitEditorChoice.textScope` (and the shell's `ForgeEditorChoice`): the
  scope a choice is graded in when it is not its module's (a registered file
  kind's editor offered by the file editors module); the editor picker and
  the panel shell's Open With grade it there.
- **Editor types and file kinds belong to the scope they are made in.**
  `ForgeKitEditorType` and `ForgeKitFileKind` take their name (and the
  type its purpose) as a `ForgeText` of their package and capture the scope
  they are constructed in (`textScope`), where `labelText` and
  `descriptionText` read them; the editor picker grades a type there
  (`scopeOfType`; the `typeScope` hook is gone), and
  `forgeEditorTypeTextScopes` maps each type's configuration description to
  that scope. Their constructors are no longer `const`.
- `ForgeEditorSettings.toggle` takes its label as a `ForgeText` (an id of
  the editor's package) instead of an English text under a generated key.
- `ForgeViewPlacementHint.groupTitle`: the group's title as a text of the
  contributing module's package (the panel shell titles the tab with it,
  resolved under that module's scope); `group` stays the joining key.
- **Texts in Tom Core's text language.** `ForgeTextScope` renders every
  text through `TomTextTemplate` (`tom_core_kernel` 1.6.0): a parameter is
  `${name}`, braces without a prefix are plain text, a `ForgeText`
  parameter is resolved under the scope first.
- `forgeSectionAuthId` and `forgeGroupAuthId`: the authorization ids of a
  configuration description's sections and their groups;
  `forgeConfigurationAuthIds` lists them too.
- **Loading an application's texts**: `forgeInstallTextResources(asset)`
  loads the file `buildkit :tom-resources` assembled and installs it as Tom
  Core's text resources (`forgeInstallTexts` installs a map), and
  `forgeInScope(scopePath, body)` constructs a module in the (nested) scope
  the application mounts its package under.
- **UI authorization of views, editors, settings and notification actions**
  (`forge_element_auth.dart`): the element ids `forgeViewAuthId`,
  `forgeEditorAuthId`, `forgeConfigurationAuthId`, `forgeSettingAuthId`
  (`forgeElementName`, `forgeSettingControlSuffix`,
  `forgeConfigurationAuthIds`); `ForgeAuthGrade` hands an owner's grade to
  its subtree; `forgeBindViewAuth` / `forgeViewAuth` / `forgeViewBody`
  (`ForgeViewPlacementHint.authId` overrides a view's id);
  `ForgeEditorPicker` grades its choices (`ForgeEditorChoices.grades`,
  `withheld`, `canOpen`, `openable`, `isRefused`; `runOpen`, `onRefused`,
  `scopeOfType`, `scopeOfHostChoice`, `opensReadOnly`,
  `applyAuthorization`), Open With lists a disabled editor inactive, and a
  refused document shows `forgeEditorNotPermittedMessage`;
  `ForgeEditor.authorizationReadOnly` (reported by the default
  `capabilities.isReadOnly`), with `forgeEditorReadOnly` and
  `forgeEditorRefuses`: `executeAction` refuses the standard editing actions
  that change a read-only editor, and auto-save does not write it;
  notifications offer only actions of grade full
  (`forgeNotificationActionAuth`).
- **UI authorization of actions** (the workspace guideline
  `ui_authorization.md`): `forgeActionAuth(action)` grades an action by its
  `ForgeAction.authPath` under the scope its label is read under;
  `ForgeTextScope.auth(id)`; `forgeActionListed`, `forgeActionPermitted`,
  `forgeActionMayRun` (refuses and writes `[FA] refused ...` to the trail
  switched on with `kForgeActionAuthDebug`), `forgeRunHeaderAction`,
  `forgeNotPermittedTooltip` (worded by the host through
  `forgeNotPermittedTooltipText`) and `ForgeAuthorizationBuilder` (rebuilds on
  `TomAuthorization.refresh()`). `ForgeActionState` carries `auth` and
  `notPermitted`; the menu, command list, action bar and context menu models
  leave out an action of grade none and disable one the user may not run;
  `DefaultKitApi.executeAction` and `isActionEnabled` refuse it. The barrel
  exports `TomAuthState` and `TomAuthorization`.
- **Texts under the owner's scope** (the workspace guideline `i18n.md`):
  `ForgeTextScope` (captures `TomScope.current`; `resolve`, `text`, `pathOf`,
  `root`), `forgeTextLookup`, `ForgeTextScopeWidget` (`of`, `resolve`,
  `keep` for a route); `ForgeKitModule.textScope` (the scope the module was
  constructed in); `forgeModuleActions` and the module registry bind a
  module's titled actions to its scope; `ForgeContributedConfiguration.textScope`,
  `forgeConfigurationTextScopes` / `forgeConfigurationTextScopesOf`,
  `ForgeConfigurationValues(textScopes:)`, `textScopeOf`, `setTextScope`;
  `ForgeNotificationTexts` (`showInformationText`, `showWarningText`,
  `showErrorText`). Re-exports `ForgeText` and `ForgeTextResolver`. Takes
  `tom_core_kernel`.
- `ForgeConfigurationBindingsExtra`, `forgeConfigurationBindings` /
  `forgeConfigurationBindingsOf`: a module contributes the storage bindings
  its settings name (a configuration file of its own, a service owning the
  values); the application hands them to its `ForgeConfigurationValues`.
- `ForgeKitPreferences.externalToolPaths`: every external tool path set,
  by tool id (kept as `forge.tools.<id>.path`).
- `DefaultShortcutManager.defaultKeyOf` / `defaultChordOf`: the key or chord
  a module registered for an action (a chord bound by a module, not by an
  override, is now remembered as its default).
- **Editor settings as configuration:** `ForgeKitEditorType.configuration`
  (an editor type's options as a configuration description; the application
  collects it with its modules'), `ForgeEditorSettings` (the text settings'
  *Font*, *Indentation*, *Display* and *Undo* groups and the storages of an
  editor type's own options) and `ForgeEditorSettingBinding`
  (`forge.editors`), which stores them through the kit preferences under
  `forge.editor.textSettings` / `forge.editor.specificConfig` in the
  encodings they always had. `ForgeKitPreferences.textSettingsFromJson` /
  `textSettingsToJson` and `editorSpecificConfigs` are public.
- **Configuration contributions and values:** a module hands its
  components' configuration descriptions (`tom_forge_core`) over as a
  `ForgeConfigurationDescriptionsExtra` (`forge.kit.configurationDescriptions`);
  `forgeConfigurationDescriptions(registry)` / `forgeConfigurationDescriptionsOf(api)`
  collect them from every registered module (the first description of an id
  wins). `ForgeConfigurationValues` keeps their values through the
  state-store port: `valueOf` (the stored value when valid, else the default;
  a refused stored value is reported in `problems` / `onProblem`), `set`
  (validates; refused values are not written), `reset`, `isStored`,
  `isVisible` / `isEnabled`, `listenable`, `changes`, `load` / `reload` /
  `flushed`; settings with a storage path share their key's document, and
  the writes of one gesture are one store write. `tom_configuration_ui`
  draws the tiles.
- **Bindings, companions and hooks in `ForgeConfigurationValues`:** a
  setting whose storage names a binding is read from, written to (coalesced
  per gesture, nothing before `load`) and followed through that
  `ForgeSettingBinding` (`bindings:`, `addBinding`; a missing binding keeps
  the default and `set` refuses, `storageProblem`); state-store settings
  behave as before. A setting's companions are kept and `reset` clears them
  too; settings that keep no value are not stored. The hooks a setting
  names run through the service's `hooks` registry: `contextFor`,
  `runAction` (a returned value is written; a missing or throwing hook is a
  failure), `startFlow` (the done step's value is written), `checkToolPath`
  / `detectToolPath` (the application's hints merged), `choicesFor`,
  `statusOf` / `watchStatus`, `catalogueOf`, `keyBindingRows`. Modules hand
  hooks over as a `ForgeConfigurationHooksExtra`
  (`forge.kit.configurationHooks`), merged by `forgeConfigurationHooks` /
  `forgeConfigurationHooksOf`. Trail: `kConfigurationValuesDebug` (`[CV …]`)
  for reads, writes, binding changes and hook runs.

- `ForgeExternalTool.buildHelp(context, copy, checkAgain:)`: help a tool
  shows in its row while its copy is not usable (default none); the panel
  shell's *External Tools* section shows it under the row instead of the
  download line.
- **External tools** in the kit: `ForgeExternalTool`, `ForgeToolCopy`,
  `ForgeToolState` (from `tom_forge_shell`, which re-exports them with the
  kit) and the extra `ForgeExternalToolsExtra` (`forge.kit.externalTools`),
  so a kit module contributes the rows of the panel shell's *External Tools*
  section without the shell.
- **Open With ▸** as data: `forgeOpenWithMenuEntry(picker, choices)` builds
  the context-menu entry for an item with more than one editor (null
  otherwise) — the editors, each opening the item once (`openOnce`, or the
  application's `open:`), the default checked and labelled `(default for
  .md)`, and an inner **Set default for .md ▸** (or the content type) whose
  checked entry is the default and whose others make themselves the default
  without opening anything. Ids `forgeOpenWithMenuId`,
  `forgeOpenWithSetDefaultMenuId`, `forgeOpenWithChoiceMenuId`,
  `forgeOpenWithDefaultMenuId`; `forgeOpenWithDefaultScope`.
- Choosing the editor: `ForgeEditorPicker` (`ForgeKitApi.editorPicker`) —
  for a `ForgeContentItem` (a URI with an optional content type) the editors
  of every module and editor type, by extension and by content type, with the
  default marked (`ForgeEditorChoices`); `openOnce`, `open`, `setDefault` /
  `setDefaultId` / `clearDefault` per content type or per extension
  (`ForgeEditorDefaultScope`), kept in a `ForgeEditorDefaults`, and an
  application-supplied `fallback` choice for content nobody takes.
  `ForgeKitEditorChoice.contentTypes` and `ForgeKitEditorType.contentTypes`
  (and `icon`) declare the content types an editor opens;
  `ForgeKitModule.contentTypeEditorChoices` and `editorChoicesForContent`
  let a module offer editors by content type. `ForgeKitPreferences`
  implements `ForgeEditorDefaults`: content-type defaults under the new key
  `forge.files.contentTypeDefaults`, extension defaults under
  `forge.files.typeDefaults` as before. `DefaultKitApi` takes `editorTypes`
  and `fallbackEditor` and opens a type with `openWithEditorType`. Helpers
  `forgeNormalizeContentType`, `forgeContentTypeAccepted`,
  `forgeExtensionOf`.
- Quick open as a contribution: `ForgeQuickOpenExtra` (a builder taking a
  `ForgeQuickOpenRequest` — the API, the `ForgeQuickOpenMode` (all,
  actions, chord), the search field the application hosts, the chord
  pending, what to do on open file, help and settings — with the modes it
  shows and a priority), found with `forgeQuickOpenBuilderFor`;
  `ForgeKitModulesHost` (`DefaultKitApi` is one) and `forgeKitModulesOf`,
  the registered modules of an API; `ForgeTerminalSectionsExtra` and
  `forgeTerminalSectionsHint`, where an application shows its terminals.
- View ports for the file explorer, Search and Problems views:
  `ForgeFileNavigator` (open a file at a line and column; implemented by
  the panel shell's API) with `ForgeOpenFileAt` and `forgeOpenFileAtOf`
  (falls back to `ForgeKitApi.openFile`); `ForgeExplorerSelection`,
  `ForgeSearchQueryState` and `ForgeWorkspaceRoot` (implemented by the
  panel shell's state).
- Contributed views: `ForgeViewPlacementHint` (a stable id, a
  `ForgeViewRole` — navigation, details, messages —, a group with its icon,
  an order; no panel, tab or window), handed over per view in a
  `ForgeViewContributionsExtra`; `forgeContributedViews` answers the
  registered modules' views with their hints, `forgeContributedViewById`
  finds one. `ForgeActiveEditorListenable` (implemented by `DefaultKitState`)
  and `ForgeRevisionRestorer`, the two ports the Revisions view needs.
- `ForgeKitEditorType.actionDescriptors`: the editor's own actions as its
  package declares them, so an application lists them (the panel shell: in
  its shortcut editor) before an editor of the type is open, without naming
  the editor. Empty by default.
- File kinds: `ForgeKitFileKind` (an id, a label and icon for Open With, the
  extensions and a factory taking a `ForgeFileKindRequest`: the session, the
  module, the application's API) and `ForgeFileKindRegistry`, which the
  application fills and hands its file module. `ForgeSessionFile` binds an
  editor's controller to its `ForgeFileSession` (re-exported from
  `tom_file_session_ui`, the implementation `tom_file_editors` uses too); the kit re-exports
  `ForgeFileSession`, `ForgeFileSessionState`, `ForgeFileSaveOutcome` and
  `forgeReadOnlyAbove` from `tom_file_session` (a new dependency).
- Editor types without layout: `ForgeKitEditorType` (an id, a name, the file
  extensions it opens by default and a factory) and `ForgeKitEditorRequest`
  (the file, its content, the module, the application's API, its file system
  and an opaque host value). An editor adapter exports its type; the panel
  shell takes them through its components. `ForgeKitApiProvider` and
  `forgeKitApiOf`: the API a module was activated with, which an editor made
  for it reaches the application through.
- A layout-free placement hint: `ForgeEditorHost.showEditor` and
  `openEditorFor` and `ForgeKitApi.openFile` take `placement:`, an opaque
  value the application interprets (e.g. `ForgeNavigationLocation.placement`);
  `DefaultKitApi.openFile` passes it to the editor host. Implementers of
  `ForgeEditorHost` add the parameter.
- `ForgeKitModuleRegistry.allKitModules`: every registered module, whatever
  the host's module type; the context-menu controller and
  `DefaultKitApi.openFile` iterate it.
- `ForgeKitStatusItemsExtra`: a module's status items as data, the one
  `ForgeModuleExtra` kind the kit defines.
- The models the elements of `tom_forge_shared_ui` draw: `ForgeActionState`
  (with `forgeActionEnabled`), `ForgeActionBarModel` with
  `ForgeActionBarSection`, `ForgeMenuModel` with `ForgeMenuActionEntry` and
  `ForgeMenuSeparatorEntry` (and `forgeMenuTitle`), `ForgeCommandListModel`.
  `ForgeKitStatusItem` gains an `icon`.
- The routing to the active editor, shared by the panel shell and any editor
  surface: `installForgeStandardEditingActions`, `forgeActionIdForKey`,
  `forgeFindActionId` and `ForgeEditorStateSink`, which `DefaultKitState`
  implements.

## 0.1.0

- The layout-free part of `tom_forge_shell`, taken out of it with its history:
  the components and editor contracts, the actions, shortcut bindings and
  shortcut menus, the action registry and shortcut manager, the module
  storage, dialogs, navigation history (interface), outline, workspace state,
  file decorations, accessibility, the context-menu controller and the host
  ports, the editor integration (`ShellEditorIntegration`, typed on
  `ForgeKitApi`) and the default services.
- `ForgeKitState`, `ForgeKitApi`, `ForgeEditorHost`, `ForgeStateStore`
  (interface), `ForgeKitModule` with `ForgeModuleExtra`s,
  `ForgeKitModuleRegistry` and `DefaultKitModuleRegistry`, `DefaultKitApi`
  and `DefaultKitState`, `ForgeKitStatusItem`, `ForgeKitEditorChoice`,
  `ForgeAutosaveController`, `ForgeKitPreferences`.
- The state-store port: `ForgeStateStore` with `ForgeMemoryStateStore`,
  `ForgeSharedPreferencesStateStore` and `ForgeFileStateStore`, and
  `ForgeCoalescedStateWriter`. `ForgeKitPreferences` and
  `DefaultWorkspaceStateManager` read and write only through a store, once
  per gesture and never before the start's restore; `DefaultKitApi.restore`
  and `flushed`.
- `example/`: a minimal application over `DefaultKitApi`, built for the web,
  iOS, Android and macOS.
- `ForgeContextMenuEntry`, `ForgeQuickPickItem` and `StatusBarAlignment` are
  re-exported from `tom_forge_core`, where they moved from
  `tom_forge_shared_ui` (plain data both draw on; `tom_forge_shared_ui`
  re-exports them too).
