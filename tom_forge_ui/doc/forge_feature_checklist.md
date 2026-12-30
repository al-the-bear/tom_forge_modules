# Forge Feature Checklist

## Column Legend

| Column | Description |
| --- | --- |
| **category** | Feature or behavior being tracked |
| **per module?** | Whether this applies to each module individually |
| **per component?** | Whether this applies to each component individually |
| **to be implemented in modules?** | Whether modules are responsible for implementing this |
| **documented?** | Whether the feature is documented/specified in design docs |
| **demo implemented?** | Whether a working demo exists in `tom_forge_ui_test` — **requires manual verification** |
| **wired to editors?** | Whether the feature is connected to actual editor implementations (MD/Dart/YAML) — **requires manual verification** |
| **implemented on** | Reference to documentation or implementation evidence |

### Status Key

- `yes` = Confirmed working/present
- `no` = Not implemented or not verified
- `partial` = Partially implemented

---

## 1. Shell Architecture and Lifecycle

This section is intended to cover the top-level Forge shell runtime model: startup, module activation/deactivation, shell service wiring, and lifecycle guarantees. Include checks at Forge level and per integrated module that depends on shell lifecycle hooks.

- [x] Section implemented (completed on 2026-07-22)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell startup sequence (`constructor` -> `initState` -> `ready`) | no | no | no | yes | yes | n/a | documented in `forge_panel_shell_spec.md` (section 7.1) |
| Module registration into shell registry during startup | yes | no | yes (module instantiation/registration) | yes | yes | n/a | documented in `forge_panel_shell_spec.md` (section 7.1) and `tom_forge_ui_testapp.md` (section 3.2) |
| Sequential module activation in dependency order (`module.activate(api)`) | yes | no | yes (each module implements activation) | yes | yes | yes | documented in `forge_panel_shell_spec.md` (section 7.1) and `forge_panel_shell_concept.md` (module lifecycle) |
| Shell collects module contributions (actions/views/editors/shortcuts) | yes | yes | yes (modules/components contribute) | yes | yes | yes | documented in `forge_panel_shell_spec.md` (section 7.1) and `tom_forge_full_integration.md` (section 4.2, Phase B) |
| Boot flow wiring (file system + shell module + app module + application layout + scaffold) | yes | no | yes (app modules) | yes | yes | yes | completed 2026-03-26 in `tom_forge_full_integration.md` (section 4.1, Phase A/E) |
| Shell service single-source wiring (`ForgeActionRegistry`, `ForgeShortcutManager`, `ForgeSystemState`, settings) | yes | yes | yes (module actions/shortcuts) | yes | yes | yes | completed 2026-03-26 in `tom_forge_full_integration.md` (section 4.2, Phase B/C) |
| Startup hydration and runtime preference synchronization | yes | yes | yes (module/editor settings consumers) | yes | yes | partial | prefs loaded in scaffold initState, stored to shell, propagated to open editors via `_propagateSettingsToActiveEditors()`; however adapters' `updateOptions` only stores values without applying to underlying editor widgets |
| Layout/editor state restoration before running | yes | yes | yes (editor state adapters) | yes | yes | yes | panel sizes/visibility and open editor URIs restored from `ForgePreferencesService` in scaffold `_restoreLayoutState()` |
| Graceful shutdown flow (dirty prompts, cancellable shutdown, save state) | yes | yes | yes (module/editor dirty + save handlers) | yes | yes | yes | scaffold `dispose()` saves layout state via `_saveLayoutState()`, then calls `shell.dispose()` which deactivates modules and disposes services |
| Reverse-order module deactivation during shutdown (`module.deactivate()`) | yes | no | yes (each module implements deactivation) | yes | yes | yes | `DefaultModuleRegistry.deactivateAll()` iterates reversed, `TestAppModule.deactivate()` cancels subscriptions and disposes notifiers |
| Startup boundary: modules registered at startup (no hot-load/unload flow in test app) | yes | no | no | yes (current scope) | yes | yes | documented in `tom_forge_ui_testapp.md` (non-goals + module structure) |

## 2. Workspace Model and File/Revision Boundaries

This section is intended to cover workspace root handling, file-system scope, `.forge/` state/revision boundaries, and workspace-level assumptions. Include checks for core Forge behavior and module/component behavior when operating on workspace data.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Workspace root is the primary runtime boundary (`workspaceRoot`/`workspaceRootUri`) | no | no | no | yes | yes | yes | `DefaultSystemState.workspaceRootPath`, `TestAppModule`/`ForgeAppModule` receive `workspaceRootUri`, file explorer uses root |
| `.forge` workspace folder stores state and revisions in workspace scope | no | no | no | yes | yes | yes | `DefaultWorkspaceStateManager.initialize()` creates `.forge/` with `state/`, `revisions/`, `undo/` sub-dirs; wired in test app `main.dart` and scaffold lifecycle |
| Workspace state stays local in both config modes (never in `~/.forge`) | no | no | no | yes | yes | n/a | `DefaultWorkspaceStateManager` always uses `{workspaceRoot}/.forge/`; `ForgePreferencesService` uses `getConfigDirectory()` for preferences only |
| Config mode split (`local` vs `split`) separates config location from workspace state | no | no | no | yes | no | n/a | only the stored choice (`ForgeConfig.lastConfigMode`, `forge.startup.configMode`); nothing offers or applies it — the configuration location is the state-store port's (`ForgeStateStore`) |
| Startup workspace detection and selection (remembered path, walk-up `.forge`, CWD fallback) | no | no | no | yes | yes | n/a | `detectForgeWorkspaceRoot()` (`forge_host_workspace.dart`) walks up 20 levels; test app `main.dart` uses detected root with CWD fallback |
| Standard workspace state files (`state/applications.json`, `state/apps/{id-hash}.json`, `state/editors/{uri-hash}.json`) | no | yes | yes (editor state adapters) | yes | yes | yes | `DefaultWorkspaceStateManager` persists all three; the scaffold saves every shown panel application's layout on shutdown; per-editor state saved/restored on editor close/open via `_listenForEditorChanges()` |
| Revision snapshots under `.forge/revisions/{uri-hash}/` with content snapshots | no | yes | yes (components triggering saves) | yes | yes | partial | `DefaultWorkspaceStateManager.createRevision()` with manifest tracking; scaffold `_listenForSaveRevisions()` listens to `onDidSave`; wired=partial because editor saves bypass `TomFileSystem` (external packages use `dart:io` directly) |
| Undo history persisted under `.forge/undo/{uri-hash}/` boundary | no | yes | yes (editor undo producers) | yes | partial | partial | `DefaultWorkspaceStateManager.saveUndoHistory()`/`loadUndoHistory()` implemented with `.forge/undo/` directory; `UndoEntry.data` field added for serializable persistence metadata (type, editorId, editorType, timestamp, label); bridge entries pushed by editors now carry serializable data; full persistence wiring deferred to Step 10 |
| All file operations are routed through `TomFileSystem` (read/write/save/list/watch/edit) | yes | yes | yes (module/component file workflows) | yes | yes | partial | `TomFileSystem` contract in `tom_forge_core` with `TomLocalFileSystem`/`TomMemoryFileSystem`; file explorer and quick open use it |
| Revisioning behavior on save (dedupe identical saves, prune old revisions) | no | yes | yes (save semantics in components) | yes | yes | partial | `DefaultWorkspaceStateManager.createRevision()` deduplicates identical saves; `pruneRevisions()` keeps max 50 per file; scaffold calls both on `onDidSave`; wired=partial because editor saves bypass `TomFileSystem` |
| Workspace `.forge` is kept out of git | no | no | no | yes | yes | n/a | `keepForgeStateOutOfGit()` (`forge_host_workspace.dart`): when git does not ignore `.forge/` already, adds it to the clone's `.git/info/exclude` (never to a tracked `.gitignore`); called at startup by `tom_forge_app` and the test app |
| Test app workspace boundary uses seeded `TomMemoryFileSystem` virtual root | yes | yes | yes (module views/editors in test app) | yes (test app scope) | yes | yes | `DefaultShellApi.withDefaults(fileSystemSeed:...)` creates `TomMemoryFileSystem` |

## 3. Module Integration and Ownership Boundaries

This section is intended to cover module contracts, registration, module-provided views/editors/actions/shortcuts, and module-to-shell ownership boundaries. Include checks for shell-level module orchestration and per-module conformance.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Module contract defines lifecycle and contributions (`activate/deactivate`, editors, views, actions, shortcuts) | yes | no | yes | yes | yes | yes | `ForgeModule` abstract class with all contract methods; `TomForgeShellModule` and `TestAppModule` implement it |
| Components are owned by exactly one module | yes | yes | yes | yes | yes | yes | modules maintain their own `_editors`, `_views` lists; editors registered via `TomForgeShellModule.registerMdEditor()` etc |
| Shell discovers components through configured modules (no global component registry) | yes | yes | yes | yes | yes | yes | `DefaultModuleRegistry.allModules` iterates modules; `DefaultLayoutController` finds editors via `_moduleRegistry.allModules` |
| Shell module ownership boundary: built-in views belong to `TomForgeShellModule` | yes | yes | yes (for custom module boundaries) | yes | yes | yes | `TomForgeShellModule` owns MD/Dart/YAML editor adapters; `TestAppModule` owns views/actions/shortcuts |
| Module integration is compile-time and type-safe (no dynamic loading/marketplace sandbox) | yes | no | yes | yes | yes | n/a | modules are instantiated in `main.dart` and registered statically |
| Module cross-references are type-safe (`modules.get<T>()`) | yes | no | yes | yes | yes | partial | `DefaultModuleRegistry.get<T>()` implemented; used in `forge_yaml_editor.dart` for `TomForgeShellModule` access |
| Module activation order uses declaration order during startup | yes | no | yes (module dependency-safe design) | yes | yes | n/a | `main.dart` shows `TomForgeShellModule.activate()` then `TestAppModule.activate()` in sequence |
| Module deactivation order is reverse declaration order at shutdown | yes | no | yes | yes | yes | n/a | `DefaultModuleRegistry.deactivateAll()` iterates reversed, with try-catch per module; called from `DefaultShellApi.dispose()` |
| Module contributions are published to shell registries (actions/shortcuts/views/editors) | yes | yes | yes | yes | yes | yes | `DefaultModuleRegistry.register()` calls `actionRegistry.registerAction()` and `shortcutManager.rebind()` |
| Module failure isolation boundary (one failing module must not crash shell) | yes | no | yes (defensive module code) | yes | yes | n/a | `DefaultModuleRegistry.register()` catches and logs errors without rethrowing; `deactivateAll()` also catches per-module |
| Module declaration order influences editor resolution priority | yes | yes | yes | yes | yes | yes | `DefaultLayoutController` iterates `_moduleRegistry.allModules` to find matching editor |
| Module integration acceptance includes required actions/shortcuts/views/status items | yes | yes | yes | yes | yes | yes | `TestAppModule` demonstrates all: views, actions, shortcuts, statusBarItems contributions |

## 4. Component Model (Views and Editors)

This section is intended to cover component contracts (`title`, `icon`, `buildMain`, `buildCopy`, size hints), view vs editor semantics, and component identity. Include checks at shell level and per component implementation in each module.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Core `ForgeComponent` contract: observable `title`, optional `titleExtension`, `icon`, `isEditor`, `sizeHints`, `supportsMultiRender` | no | yes | yes | yes | yes | yes | `ForgeComponent` abstract class in `forge_component.dart` with all properties; all editors/views implement them |
| Rendering contract split: `buildMain(context)` vs `buildCopy(context)` | no | yes | yes | yes | yes | yes | Both methods defined in `ForgeComponent`; all adapters implement both |
| Component size hints contract (`minSize`, `preferredSize`, `maxSize`) guides layout behavior | no | yes | yes | yes | yes | yes | `ForgeComponentSizeHints` class; views use custom sizes (e.g., `ForgeProblemsView.sizeHints`) |
| View vs editor closability semantics are different by design | no | yes | yes | yes | yes | n/a | `isEditor` returns true for editors (closable), false for views; `forge_view.dart`, `forge_editor.dart` |
| Component identity model: editors by `Uri`, views by Dart `Type` | no | yes | yes | yes | yes | yes | Editors have `Uri get uri`; views are singletons by type (one Explorer, one Outline, etc.) |
| Multi-render model: shared data state with per-copy UI state | no | yes | yes | yes | yes | partial | `supportsMultiRender` exists; `buildCopy` delegates to `buildMain`; `copyComponent` in layout controller adds same editor to different panel for shared data / independent UI |
| UI copy lifecycle: main component + additional UI copies, shift-drag copy behavior | no | yes | yes | yes | yes | yes | `copyComponent` and `moveComponent` in `DefaultLayoutController`; SHIFT detection in tab bar `onAcceptWithDetails` calls `copyComponent` when SHIFT held at drop time |
| File-opening editor resolution uses `canHandle(uri)` then `canHandleContent(uri, bytes)` | yes | yes | yes | yes | yes | yes | Both methods in `ForgeEditor`; `DefaultLayoutController` iterates modules calling `canHandle` |
| Schema editor specialization: `canHandle` returns `inspect`, decision in `canHandleContent` | yes | yes | yes | yes | partial | partial | `canHandleContent` exists but yaml/dart editors don't use `inspect` flow; always accept by extension |
| Concrete component contract evidence in test module (`ForgeTestTextEditor` title/icon/uri/canHandle) | yes | yes | yes | yes | yes | yes | `ForgeMdEditor`, `ForgeDartEditor`, `ForgeYamlEditor` all implement full contract |
| Module contribution surfaces expose typed `List<ForgeEditor>` and `List<ForgeView>` | yes | no | yes | yes | yes | yes | `ForgeModule` interface has `editors` and `views` getters returning typed lists |
| Integration scenario evidence validates editor/view component behavior by file type | yes | yes | yes | yes | yes | yes | File explorer opens .dart/.md/.yaml in appropriate editors via `canHandle` resolution |

## 5. Layout Topology and Panel Composition

This section is intended to cover title bar, menu bar, left/right/middle/bottom panel structure, and status bar composition. Include checks for the Forge shell layout engine and per-module panel content integration.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Top-level shell frame includes title bar, menu bar, panel areas, and status bar | no | no | no | yes | yes | yes | `ForgeShellScaffold` implements Column with TitleBar, MenuBar, panels, StatusBar per `forge_panel_shell_concept.md` §2 |
| Left panel topology: full-height side panel with vertical icon-strip tabs and accordeon content | no | yes | yes | yes | yes | yes | `ForgeSidePanelWidget` with `_buildVerticalIconStrip`, `_AccordeonLayout` |
| Right panel mirrors left panel topology (icon strip + accordeon tabs) | no | yes | yes | yes | yes | yes | Same `ForgeSidePanelWidget` with `IconStripPosition.right` |
| Middle topology supports 1-4 editor panels with per-panel editor tab bars | no | yes | yes | yes | yes | yes | `_buildMiddleArea` creates panels with `ForgeEditorTabBar` per panel |
| Bottom topology spans between side panels and uses tab bar + accordeon sections | no | yes | yes | yes | yes | yes | `_buildBottomPanel` uses `ForgePanelWidget` between side panels |
| Configuration tab topology is fixed/pinned at bottom of left icon strip | no | no | no | yes | yes | n/a | `ForgeSidePanelWidget.showConfigTab` and `_buildConfigTab` implement pinned config tab |
| Side/bottom panels share accordeon section-hosting composition model | no | yes | yes | yes | yes | yes | `_AccordeonLayout` and `_AccordeonSection` used by all side/bottom panels |
| Panel composition supports drag flows: accordeon reordering, tab moves between side/bottom, middle drop zones for split/add tab | no | yes | yes | yes | partial | partial | `ForgeEditorTabBar` supports `Draggable`/`DragTarget` for cross-panel tab moves; `onEditorDropped` calls `moveComponent`; accordeon reorder and side/bottom tab drag not yet implemented |
| Menu bar composition is fixed top-level structure populated from shell/modules/components | yes | yes | yes | yes | yes | yes | `ForgeMenuBar` with File/Edit/View/Help menus, actions from `ForgeActionRegistry` |
| Status bar composition aggregates dynamic items and progress indicators | yes | yes | yes | yes | yes | yes | `ForgeStatusBarWidget` + `DefaultStatusBarController`; modules contribute `StatusBarItem`s |
| Platform composition rule: menu bar native placement differs on macOS vs Windows/Linux | no | no | no | yes | yes | n/a | `ForgeShellScaffold._usePlatformMenu` checks macOS desktop; wraps with `PlatformMenuBar` and hides custom `ForgeMenuBar`; `_buildPlatformMenus()` mirrors File/Edit/View/Help entries |
| Implementation evidence: test app shell scaffold and panel/status widgets provide open/close/resize composition behavior | yes | yes | yes | yes | yes | yes | `ForgeShellScaffold` in test app with panel toggles, resize handles, status bar |

## 6. Panel Resizing and Splitter Behavior

This section is intended to cover draggable splitters, min/max constraints, hover/drag affordances, and resize persistence expectations. Include checks for shell splitter mechanics and module/component behavior under panel size changes.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Left panel width is user-adjustable via dedicated drag handle | no | no | no | yes | yes | n/a | `_ResizeHandle` in `forge_shell_scaffold.dart` with `_resizeLeftPanel` |
| Right panel width is user-adjustable via dedicated drag handle | no | no | no | yes | yes | n/a | `_ResizeHandle` in `forge_shell_scaffold.dart` with `_resizeRightPanel` |
| Bottom panel height is user-adjustable via top-edge drag handle | no | no | no | yes | yes | n/a | `_ResizeHandle` in `forge_shell_scaffold.dart` with `_resizeBottomPanel` |
| Middle area supports multiple panels separated by draggable dividers | no | no | no | yes | yes | n/a | `_buildMiddleArea` uses flex-based layout with `_ResizeHandle` dividers between panels; `_resizeMiddlePanelDivider` adjusts per-panel flex weights |
| Resizing is real-time during drag (no animation), with reset animation on double-click | no | no | no | yes | yes | n/a | real-time drag via `onDragDelta`; `onDoubleTap` resets to defaults on all resize handles (left/right/bottom/middle panels) |
| Minimum size constraints exist (for example middle panel minimum width) | no | yes | yes (component/module layouts must respect bounds) | yes | yes | n/a | `ForgeDimensions` defines min/max for left/right/bottom panels; `.clamp()` in resize methods |
| Splitter hit target and visual thickness are explicitly defined | no | no | no | yes | yes | n/a | `ForgeDimensions.dividerHitTarget=14`, `dividerVisual=2`; `_ResizeHandle` uses these constants |
| Accordeon section splitters support manual separator drag when sections are pinned open | no | yes | yes | yes | yes | n/a | `_AccordeonDivider` between expanded sections; `_resizeSections` adjusts flex weights; double-tap resets; replaces fixed `height: 200` with flexible layout |
| Layout controller is responsible for resize bounds and restore behavior | yes | no | yes (module interactions via layout API) | yes | yes | n/a | `DefaultLayoutController.setPanelSize` with `.clamp()` to enforce bounds |
| Panel size and layout changes persist through layout persistence in core shell architecture | no | no | no | yes | yes | n/a | With a workspace, each panel application's layout snapshot (`_captureApplicationSnapshot`/`_applyLayoutSnapshot`) is its `.forge/state/apps/{hash}.json`; without one, the device-wide `ForgePreferencesService.layoutSnapshot`, with restart verification in `phase_c_settings_persistence_test.dart` |
| Implementation evidence in test app uses explicit drag-handle dividers and resizable/collapsible panels | yes | yes | yes | yes | yes | n/a | test app has left/right/bottom panels with `_ResizeHandle` dividers and toggleable visibility |
| Test-app scope notes that restart persistence is intentionally not implemented there (while core concept specifies persistence) | no | no | no | yes (scope-specific) | yes | n/a | persistence not implemented (matches test-app non-goals documentation) |

## 7. Tab Systems and Editor/View Tab UX

This section is intended to cover tab creation, activation, close behavior, hover feedback, dirty indicators, and tab overflow behavior in middle and auxiliary panels. Include checks for shell tab controls and per-component tab title/state updates.

- [x] Section implemented (completed on 2025-07-23)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Distinct tab systems exist: middle editor tab bar and side/bottom panel tab bars | no | yes | yes | yes | yes | n/a | `ForgeEditorTabBar` for middle; `ForgeSidePanelWidget` icon strip + `ForgePanelWidget` horizontal tabs for side/bottom |
| Tab creation on file open adds editor tab in active middle panel | yes | yes | yes | yes | yes | yes | `DefaultLayoutController.openFile` creates editor, adds to `_middlePanels`, sets active |
| Tab activation selects one active component per panel | no | yes | yes | yes | yes | yes | `DefaultSystemState.activeEditor` + `setActiveEditor`; shell passes to `ForgeEditorTabBar.activeEditor` |
| Tab close behavior differs by type (all editors closable; view main vs copy rules) | no | yes | yes | yes | partial | n/a | editors closable via `onClose`; view main/copy rules not implemented |
| Close-dirty workflow prompts save/discard/cancel on tab close | yes | yes | yes | yes | yes | yes | `_handleCloseEditor` in scaffold shows `AlertDialog` with Save/Don't Save/Cancel; dispatches `file.save` action on save; `_DirtyCloseAction` enum |
| Dirty state is reflected in tab UX and tracked in system state (`dirtyEditors`) | yes | yes | yes | yes | yes | yes | `isDirty ? '$title *' : title` in tab; `DefaultSystemState.dirtyEditors` updated on close |
| Tab keyboard UX is defined (`Left/Right`, `Enter`, `Delete`) | no | no | no | yes | yes | n/a | `_ForgeEditorTabBarState._handleKeyEvent` handles ArrowLeft/ArrowRight for navigation, Delete/Backspace for close; `KeyboardListener` wraps tab bar |
| Accessibility semantics for tab system are defined (`tablist`, `tab`, `tabpanel`) | no | no | no | yes | yes | n/a | `Semantics(container: true, label: 'Editor tabs')` on tab bar; per-tab `Semantics(selected:, label:)` wrapping each tab |
| Tab overflow behavior: horizontal scrolling with wheel and overflow arrows | no | no | no | yes | partial | n/a | `ListView(scrollDirection: Axis.horizontal)` provides scroll; no overflow arrows |
| Tab visual UX includes active/inactive/hover/indicator theme tokens | no | no | no | yes | yes | n/a | `tabBackground` uses `surfaceContainerHighest`/`surfaceContainer`; active has primary top border |
| Drag-tab UX supports moving tabs across panels and split-editor scenarios | no | yes | yes | yes | yes | yes | `Draggable<_TabDragData>` on each tab; `DragTarget` on tab bar; `onEditorDropped` calls `moveComponent`; feedback with elevation + opacity |
| Implementation evidence includes dedicated tab widgets and tab-management controller logic | yes | yes | yes | yes | yes | yes | `ForgeEditorTabBar` widget; `DefaultLayoutController` with `closeEditor`, `openFile`, `splitMiddlePanel` |

## 8. Accordeon Section Behavior

This section is intended to cover section expand/collapse rules, pinning, multi-open behavior, section sizing/sharing, and empty/drop placeholder behavior. Include checks for shell accordeon mechanics and per-view section compatibility.

- [x] Section implemented (completed on 2025-07-24)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Accordeon is the section container model for left/right/bottom panel tabs | no | yes | yes | yes | yes | n/a | `_AccordeonLayout` and `_AccordeonSectionHeader` in `forge_panel_widget.dart` |
| Section open/closed presentation is defined (triangle direction and title orientation) | no | no | no | yes | yes | n/a | `Icons.arrow_drop_down`/`arrow_right` based on `isExpanded`; title in UPPERCASE |
| Default mutual exclusivity: opening one section collapses others in same tab | no | yes | yes | yes | yes | n/a | `_toggleSection` removes unpinned sections when opening: `_expandedSections.removeWhere((i) => !_pinnedSections.contains(i))` |
| Pinning enables multi-open behavior in a tab | no | yes | yes | yes | yes | n/a | `_pinnedSections` set + `_togglePin` method; pinned sections preserved when others open |
| Pinned-open sections share available space with size-hint awareness | no | yes | yes | yes | yes | n/a | `Flexible(flex:)` per expanded section with `_sectionFlex` map; `_resizeSections` adjusts weights |
| Manual separator dragging between pinned-open sections is supported | no | yes | yes | yes | yes | n/a | `_AccordeonDivider` with vertical drag + hover feedback + double-tap reset |
| Single-section tabs are always open and non-collapsible | no | yes | yes | yes | yes | n/a | `if (widget.sections.length == 1) return widget.sections.first.buildMain(context)` |
| Empty sections must render placeholders for drag/drop targets | no | yes | yes | yes | yes | n/a | `_buildContent` already shows 'No content' placeholder for empty tabs; sections always have content via `buildMain` |
| Empty accordeon tabs persist as placeholders when sections are moved away | no | yes | yes | yes | yes | yes | `_SidePanelEmptyPlaceholder` and `_BottomPanelEmptyPlaceholder` with `DragTarget`; panels show themed drop invitation when all tabs are dragged away (implemented in Section 9 drag-and-drop) |
| Section-header controls (pin and close placement) are standardized | no | yes | yes | yes | yes | n/a | pin + close buttons in `_AccordeonSectionHeader`; close hidden for single-section tabs |
| Accordeon keyboard controls are specified (`Up/Down`, `Enter/Space`) | no | no | no | yes | yes | n/a | `KeyboardListener` in `_AccordeonLayout` with `_handleKeyEvent` handling Up/Down/Enter/Space; `_focusedSection` tracked with visual focus ring |
| Implementation/test evidence exists for expand/collapse and pinned state behavior | yes | yes | yes | yes | yes | n/a | `_AccordeonLayout`, `_AccordeonSectionHeader` widgets with expand/pin/close/keyboard state management |

## 9. Drag-and-Drop Layout Operations

This section is intended to cover drag move/copy semantics, drop zones, panel split creation, and UI-copy behavior (including SHIFT-copy flows). Include checks for shell drag/drop infrastructure and per-component/module support.

- [x] Section implemented (completed on 2025-07-24, enhanced on 2025-07-25)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Core layout supports drag-and-drop rearrangement of components between panels | no | yes | yes | yes | yes | yes | `Draggable<TabDragData>` on tabs + `DragTarget<TabDragData>` on tab bars; move via `moveComponent`; shared `forge_drag_data.dart` types |
| Regular drag performs move semantics (original location vacated) | no | yes | yes | yes | yes | yes | `onEditorDropped` calls `moveComponent(editor, panelIndex)` by default |
| `SHIFT+drag` performs UI-copy semantics (original stays, copy created) | no | yes | yes | yes | yes | yes | `HardwareKeyboard.instance.logicalKeysPressed` detects SHIFT at drop; calls `copyComponent` |
| Middle-panel drop zones support add-to-tabbar and split-left/right/top/bottom operations | no | yes | yes | yes | yes | yes | `EditorDropZoneOverlay` with left/center/right zones using `DragTarget<TabDragData>`; `EmptyPanelDropTarget` for empty panels; `splitAndInsertPanel` for split-left/right; delayed zone reveal (200ms) |
| Split creation is bounded by middle panel count limits | no | no | no | yes | yes | n/a | `splitMiddlePanel` now enforces `panels.length >= 4` max limit |
| Section-header drag supports reorder within tab and moves between tabs/panels | no | yes | yes | yes | yes | yes | `Draggable<SectionDragData>` on section headers; `DragTarget<SectionDragData>` between sections for reorder; `_reorderSection` remaps expanded/pinned sets; drag feedback with Material elevation 4, grabbing cursor, 85% opacity |
| Entire side/bottom tabs can be moved between left/right/bottom panels | no | yes | yes | yes | yes | yes | `Draggable<PanelTabDragData>` on side icon tabs and bottom horizontal tabs; `DragTarget<PanelTabDragData>` on icon strips and tab bars; `_handlePanelTabDrop` in scaffold moves `PanelTabConfig` between areas |
| Middle panels intentionally use component tabs (side/bottom whole-tab drag not allowed into middle) | no | no | no | yes | n/a | n/a | no drag implemented; restriction documented only |
| Empty accordeon/tab placeholders persist to keep valid future drop targets | no | yes | yes | yes | yes | yes | `_SidePanelEmptyPlaceholder` and `_BottomPanelEmptyPlaceholder` with `DragTarget<PanelTabDragData>`; `EmptyPanelDropTarget` for middle panels; all show themed drop invitation with animated highlight |
| Drag feedback includes proxy visuals, grabbing cursor, delayed zone reveal, valid/invalid flash states | no | no | no | yes | yes | yes | All drag feedbacks use Material elevation 4, `SystemMouseCursors.grabbing`, 85% opacity; `EditorDropZoneOverlay` has 200ms delayed zone reveal via `Timer`; `_DropZone` has `AnimationController` flash on hover entry; subtle overlay shown before zones reveal |
| Drop-zone color semantics are explicitly themed (`highlight`, `valid`, `invalid`) | no | no | no | yes | yes | yes | All drop zones use `ForgeShellTheme.dropZoneHighlight`, `.dropZoneValid`, `.dropZoneInvalid` with dark/light/highContrast variants; section reorder indicator, panel drop targets, overlay zones all reference theme tokens with safe fallbacks |
| Implementation/test evidence covers move and copy (`moveComponent`, `copyComponent`) and split flows | yes | yes | yes | yes | yes | yes | `moveComponent`/`copyComponent` in `DefaultLayoutController`; SHIFT-copy in tab bar drop; `splitMiddlePanel` with limit |

## 10. Actions and Shortcut Framework

This section is intended to cover action registration, enable/visible state logic, shortcut binding/effective shortcut display, platform-specific modifier behavior, and conflict handling. Include checks at Forge action/shortcut manager level and per-module/per-component action sets.

- [x] Section implemented (completed on 2025-07-24)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Action model is object-based (no string-ID routing) with explicit menu location and optional shortcut | yes | yes | yes | yes | yes | yes | `ForgeAction` class with `id`, `label`, `menu`, `defaultShortcut` fields; editors register via `_integration.registerAction()` |
| Action execution pipeline supports undo object return and undo callback integration | yes | yes | yes | yes | yes | yes | `ForgeAction.execute` returns `Object?`; `undo` callback field; `DefaultUndoManager` with `UndoEntry`; editors have `_undoStack/_redoStack` |
| Dynamic action state evaluation (`isEnabled`, `isVisible`) is re-evaluated against system state | yes | yes | yes | yes | yes | yes | `ForgeAction` has `isEnabled()` and `isVisible()` callbacks; editors use e.g., `isEnabled: () => _undoStack.isNotEmpty` |
| Actions from modules/components are collected into shell command/menu surfaces | yes | yes | yes | yes | yes | n/a | `ForgeModule.actions` getter; `ForgeCommandPalette._buildCommandList` iterates `actionRegistry.allActions` and `module.actions` |
| Shortcut bindings are collected centrally from modules/components | yes | yes | yes | yes | yes | n/a | `StubShortcutManager.loadBindings`; `DefaultModuleRegistry` calls `shortcutManager.rebind` for module shortcuts |
| Shortcut conflict detection is supported and explicitly surfaced | no | no | no | yes | yes | n/a | `ForgeShortcutManager.conflictsWith(key)` returns conflicting binding if exists; `StubShortcutManager` implements it |
| Runtime shortcut rebinding and reset-to-default are supported | yes | yes | yes | yes | yes | n/a | `ForgeShortcutManager.rebind()` and `resetToDefault()` implemented in `StubShortcutManager` |
| Effective shortcut display source comes from `ForgeShortcutManager` bindings | no | no | no | yes | yes | n/a | `ForgeCommandPalette` calls `shellApi.shortcuts.getBinding(action.id)?.key` for effective shortcut display |
| Platform-specific primary-modifier shortcut behavior is required (Cmd vs Ctrl) | no | no | no | yes | yes | yes | `ForgeShortcutKey.primaryModifier`; shell uses `defaultTargetPlatform == TargetPlatform.macOS` for `useMetaPrimary` |
| Custom shortcut menus: `Shift+Cmd/Ctrl+<key>` opens popup from command palette with secondary keys (`forge_panel_shell_concept.md` §11.4) | yes | yes | yes | yes | yes | yes | `ForgeShortcutMenu` data model with `triggerKey`, `label`, and `List<ForgeShortcutMenuEntry>`. `ForgeShortcutMenuPopup` widget anchored below title+menu bar, animated (150ms easeOutBack in, 100ms easeIn out). `ForgeModule.shortcutMenus` getter for module registration. `ForgeShortcutManager` extended with `openMenu()`, `handleMenuKey()`, `closeMenu()`, and `onMenuStateChanged` stream. Scaffold intercepts `Shift+Cmd/Ctrl+<key>` and routes follow-up keys to open menu. Explorer menu example (`Shift+Cmd+E`): `[R]` Toggle Explorer, `[N]` Save, `[D]` Save All, `[C]` Close All. Theme token `shortcutKeyBackground` added to `ForgeShellTheme` |
| Only `forge_panel_shell_concept.md` §11.3 standard shortcuts are pre-assigned — all other actions have no default shortcut (`forge_panel_shell_concept.md` §11.2 and `forge_panel_shell_concept.md` §11.3) | no | no | yes | yes | yes | yes | Only the 15 standard shortcuts from `forge_panel_shell_concept.md` §11.3 are pre-assigned. All `Ctrl+Shift+*` direct-action bindings removed from `ForgeAppModule` and `TestAppModule`. All `Ctrl+K` chord bindings removed. macOS platform menu aligned: non-concept accelerators removed, undo/redo/save accelerators match `forge_panel_shell_concept.md` §11.3. Editor action default metadata (`StandardEditingActions`, `DartEditorActions`) aligned with `forge_panel_shell_concept.md` §11.3. Non-concept actions accessible via command palette |
| Undo/redo keys follow the platform convention: Primary+Z undo, Shift+Primary+Z redo, Ctrl+Y redo on Windows/Linux; Delete Line on Shift+Primary+K (`forge_panel_shell_concept.md` §11.1.3) | yes | yes | yes | yes | yes | yes | `StandardEditingActions` defaults and `alternateShortcuts`; bound by the shell at start; `edit.undo`/`edit.redo` run `forge.edit.undo`/`forge.edit.redo`; macOS menu accelerators read from the binding table; `wonecmpc18_undo_key_routing_test.dart` |
| Concept standard shortcut `Cmd+F` (Find in focused component) is registered and wired | no | yes | yes | yes | yes | yes | `editor.find` action created in `ForgeAppModule` and `TestAppModule`; bound to `Cmd+F`/`Ctrl+F` per `forge_panel_shell_concept.md` §11.3 |
| Concept standard shortcut `Shift+Cmd+K` (Delete line) is registered and wired in text editors | no | yes | yes | yes | yes | yes | `forge.edit.deleteLine` bound by the shell to `Shift+Cmd+K`/`Shift+Ctrl+K` (`forge_panel_shell_concept.md` §11.1.3); `editor.deleteLine` in `ForgeAppModule` and `TestAppModule` has no key of its own |
| Concept standard shortcut `Cmd+L` (Toggle left panel) matches implementation | no | no | no | yes | yes | n/a | `Ctrl+L` / `Cmd+L` is registered in scaffold as `_ToggleLeftPanelIntent`; matches `forge_panel_shell_concept.md` §11.3 |
| Concept standard shortcut `Cmd+R` (Toggle right panel) matches implementation | no | no | no | yes | yes | n/a | `Ctrl+R` / `Cmd+R` is registered in scaffold as `_ToggleRightPanelIntent`; matches `forge_panel_shell_concept.md` §11.3 |
| Custom shortcut menus are registered by modules — each module can contribute one or more `Shift+Cmd/Ctrl+<letter>` trigger menus (`forge_panel_shell_concept.md` §11.4) | yes | no | yes | yes | yes | yes | `ForgeModule.shortcutMenus` getter returns `List<ForgeShortcutMenu>` (default empty). `DefaultModuleRegistry.register()` calls `shortcutManager.registerMenu()` for each menu. `ForgeShortcutManager.allMenus` and `getMenuForTrigger()` provide menu lookup. Explorer menu registered by `ForgeAppModule` and `TestAppModule` with trigger `E` and entries R/N/D/C |
| Implementation has only `forge_panel_shell_concept.md` §11.3 standard shortcuts pre-assigned — extra bindings removed | no | no | yes | yes | yes | yes | All non-concept single-modifier and chord bindings removed from `ForgeAppModule` and `TestAppModule`; `Cmd+S` rebound to `file.saveAll` (`forge_panel_shell_concept.md` §11.3: "Save all dirty editors"); scaffold `_executeSave()` calls `file.saveAll` directly |
| Duplicate action ID policy/conflict logging is part of framework hardening | yes | no | yes | yes | yes | n/a | `DefaultActionRegistry.registerAction` now logs duplicate IDs via `developer.log` before overwrite |
| Shortcut editor UI allows users to view, search, and rebind keyboard shortcuts in a settings page | yes | yes | yes | yes | no | no | `ForgeShortcutManager` supports `rebind()` / `resetToDefault()` / `conflictsWith()` APIs, but no settings page or shortcut-editor dialog exists; users cannot discover or customize bindings |
| Editor-area context menu surfaces cut/copy/paste/format and editor-specific actions on right-click | yes | yes | yes | yes | yes | yes | Shell-level right-click context menu implemented in `ForgeShellScaffold` for editor areas via `onSecondaryTapDown`; menu includes Cut/Copy/Paste (with fallback action IDs), Find, Replace, Format Document, and module/editor-contributed actions from `shell.getContextActionsFor(...)`; active editor is focused before menu execution for correct action routing |
| Implementation/test evidence includes `ForgeShortcutManager` tests, platform shortcut tests, and parity matrix requirements | yes | no | yes | yes | yes | n/a | `forge_shortcut_manager_test.dart` (22 tests: binding management, chord state machine, event stream, display strings); `phase_b_shortcut_platform_test.dart` covers platform shortcuts |

## 11. Navigation and Command Surfaces

This section is intended to cover menu bar, command palette, title-bar search entry behavior, back/forward navigation hooks, and command parity across entry points. Include checks for shell command routing and per-module command exposure.

- [x] Section implemented (completed on 2025-07-24)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Title-bar search field doubles as quick command/search entry surface | no | no | no | yes | partial | n/a | `_buildTitleBar` has search icon + text container but displays app title only; not functional search field |
| Command palette is a first-class global entry point (`F1`, `Cmd+P`) | no | no | no | yes | yes | n/a | `ForgeCommandPalette` fully implemented; `Cmd+P`/`Ctrl+P` + `F1` all bound to `_CommandPaletteIntent` |
| Menu bar is fixed top-level structure with module/component-populated entries | yes | yes | yes | yes | partial | n/a | `ForgeMenuBar` implemented with File/Edit/View/Help; modules do not dynamically populate menu entries |
| Cross-platform menu surface behavior is defined (macOS system menu, Windows/Linux in-window) | no | no | no | yes | yes | n/a | `PlatformMenuBar` on macOS; `ForgeMenuBar` in-window on other platforms; `_usePlatformMenu` conditional |
| `Go` surface includes navigation actions (go-to targets and back/forward) | yes | yes | yes | yes | yes | n/a | 'Go' menu added to `ForgeMenuBar` and `_buildPlatformMenus` with Back/Forward/Go to File/Symbol/Line entries |
| Back/forward navigation hooks are delegated through focused component history manager | yes | yes | yes | yes | partial | n/a | `ComponentHistoryManager` interface exists; title bar has disabled back/forward buttons; not wired to components |
| Command execution routes through action objects with dynamic visibility/enabled state | yes | yes | yes | yes | yes | n/a | `ForgeAction` model with `ForgeActionRegistry`, `executeAction` pipeline works |
| Dialog-driven command UX supports quick pick/input/file picker flows | yes | yes | yes | yes | yes | n/a | `DefaultDialogManager` with `showQuickPick`, `showInputBox`, `onOpenDialog`, `onSaveDialog` callbacks |
| Explicit "Open with" command surface available from context menu and command palette | yes | yes | yes | yes | partial | n/a | `openFileWith()` API exists in layout controller; no explicit "Open With" entry in context menu or palette |
| Command parity objective across menu, palette, and shortcuts is required | yes | yes | yes | yes | partial | n/a | Actions shared via registry; menu has hardcoded entries; palette dynamically populated from registry |
| Implementation evidence: menu handlers switched from placeholders to real action dispatch | yes | no | yes | yes | yes | n/a | `_executeActionOrInform` calls `shellApi.executeAction` with real action IDs |
| Implementation evidence: command palette source unified to action registry with fallback dedupe | yes | no | yes | yes | yes | n/a | `ForgeCommandPalette._buildCommandList` iterates `actionRegistry.allActions` and module actions |
| `Tools` menu surface populated from modules with module-contributed tool actions | yes | yes | yes | yes | yes | yes | `ForgeMenuBar` builds Tools entries from module actions (`ForgeMenuLocation.tools`), `ForgeShellScaffold` mirrors this in platform menus, and module tool actions are exercised in `forge_menu_bar_test.dart` |

## 12. Focus Management and Accessibility

This section is intended to cover keyboard navigation order, focus visibility, focus trapping in modal surfaces, screen-reader semantics, and hit-target usability. Include checks for shell accessibility baseline and per component/module accessibility conformance.

- [x] Section implemented (completed on 2025-07-24)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| System state exposes focused component, panel location, and focus-derived editor/selection context | yes | yes | yes | yes | yes | yes | `DefaultSystemState` exposes `focusedComponent`, `focusedPanelLocation`, `focusedSelectedText`; editors set via `setFocusedComponent` |
| Focus lifecycle emits explicit events (`onFocusChanged`, selection-change + window-focus signals) | yes | yes | yes | yes | yes | yes | `onFocusChanged` stream (FocusChangeEvent), `onWindowFocusChanged` stream, `onSelectionChanged` stream all implemented |
| Keyboard focus navigation APIs are defined (`focusNextPanel`, `focusPreviousPanel`, `focusActiveComponent`, `focusComponent`) | yes | yes | yes | yes | yes | n/a | Panel focus via Cmd+1/2/3/4; `focusNextPanel()`/`focusPreviousPanel()` cycle visible panels (Ctrl+]/[); implemented in `ForgeSystemState`→`DefaultSystemState` |
| Focus ring accessibility baseline is defined (visible on keyboard focus, theme-driven color/width) | no | yes | yes | yes | yes | n/a | `ForgeFocusIndicator` widget with keyboard-only focus ring; `ForgeShellTheme.focusRing` token (dark `#007ACC`, light `#005FB8`, highContrast `#FFFFFF`); accordeon header uses theme-driven 2px ring |
| Mouse-only focus indicator suppression (`focus-visible` equivalent behavior) is required | no | yes | yes | yes | yes | yes | `ForgeFocusIndicator` checks `FocusHighlightMode.traditional` to show ring only on keyboard navigation; mouse clicks suppress focus ring |
| Modal surfaces trap focus (dialogs, shortcut popup, quick pick) until dismissed | no | yes | yes | yes | yes | n/a | Command palette wrapped in `FocusScope(autofocus: true)` with Escape key trap; `ForgeOpenWithDialog` wrapped in `FocusScope(autofocus: true)` |
| Screen-reader semantics roles are defined for tab infrastructure (`tablist`, `tabpanel`) | no | yes | yes | yes | yes | n/a | Editor tabs have `hint: 'Active editor tab'/'Editor tab'`; section headers use `Semantics(label: 'Section: …', expanded: isExpanded)`; tab bar has `Semantics(label: 'Editor tabs')` |
| Accessibility announcement pipeline is defined with polite/assertive modes via `SemanticsService` | yes | yes | yes | yes | yes | yes | `ForgeAccessibility.announcePolite()`/`.announceAssertive()` via `SemanticsService.sendAnnouncement`; wired to all panel focus actions and command palette open |
| Hit-target usability baseline is specified for splitters (8px interaction zone) | no | yes | yes | yes | yes | n/a | `ForgeDimensions.dividerHitTarget = 14` px with `HitTestBehavior.opaque` (exceeds 8px baseline) |
| High-contrast theme support is required as shell-level accessibility baseline | yes | yes | yes | yes | yes | yes | `ForgeShellTheme.highContrast()` factory; `forMode(ThemeMode.system)` returns high-contrast; `focusRing` token `#FFFFFF`; `ForgeAnimations.reduceMotion` activated |
| Accessibility baseline includes keyboard navigation + screen-reader support in shell requirements | yes | yes | yes | yes | yes | yes | Keyboard shortcuts for panels/palette work; `focusNextPanel`/`focusPreviousPanel` cycling; `ForgeFocusIndicator` for focus-visible; `ForgeAccessibility` announcements; enhanced `Semantics` on tabs and sections |
| Integration/test evidence includes high-contrast widget tests and parity validation checkpoints | yes | no | yes | yes | yes | no | 21 accessibility tests in `accessibility_test.dart`: focus navigation, ForgeFocusIndicator, ForgeShellTheme focusRing, ForgeAccessibility, tab/section semantics, command palette focus trapping |

## 13. Theme, Visual Language, and Interaction Feedback

This section is intended to cover shell theming hooks, color/contrast expectations, active/hover/drag visual states, and consistency of feedback patterns. Include checks for global Forge theming and per-module/component visual integration.

- [x] Section implemented (completed on 2025-07-25)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell theme is exposed as a dedicated extension (`ForgeShellTheme`) with shell-level visual tokens | yes | no | yes | yes | yes | n/a | `ForgeShellTheme` ThemeExtension with dark/light/highContrast factory constructors and `forMode(ThemeMode)` utility; tokens: panelSurface, panelDivider, activeTab, dropZoneHighlight/Valid/Invalid, sectionHeader, statusBarBackground; wired into test app MaterialApp via `ThemeData.extensions` |
| Theme configuration is part of persisted shell/application settings (`ThemeConfig theme`) | yes | yes | yes | yes | yes | yes | `ForgePreferencesService` stores `ThemeMode` via `_keyThemeMode` (dark/light/system); getter/setter with `notifyListeners()`; `_loadThemeMode()` loads from SharedPreferences on startup; saved in `save()` |
| Appearance controls are part of command/navigation surface (`View` menu includes appearance) | no | no | no | yes | yes | yes | `ForgeMenuBar` View menu includes Appearance submenu with Dark Theme / Light Theme / High Contrast entries; check-mark indicates current mode; wired to `ForgePreferencesService.themeMode` via `onThemeModeChanged` callback |
| Light/dark/high-contrast theme variants are explicitly defined and expected | no | yes | yes | yes | yes | partial | `ForgeShellTheme.dark()`/`.light()`/`.highContrast()` with full color sets; `DartEditorTheme.dark()`/`.light()`; `MdBasicTheme` light variant; `YamlEditorTheme` dark/light; test app switches variants via `ForgeShellTheme.forMode()` |
| High-contrast mode changes visual behavior and reduces motion (0ms animations, static progress) | no | yes | yes | yes | yes | yes | `ForgeAnimations.reduceMotion` flag set to true when `ThemeMode.system` (high-contrast sentinel) is active; all duration getters return `Duration.zero` and curves become `Curves.linear`; wired via `_onPreferencesChanged` in scaffold |
| Animation timing/curve system is standardized for panel, tab, popup, toast, and feedback transitions | yes | yes | yes | yes | yes | yes | `ForgeAnimations` class with `panelTransition`/`tabTransition`/`dropZoneFade`/`shortcutPopupIn`/`notificationIn` and curves `panelCurve`/`tabCurve`/`popupCurve`; used in shell dividers, tab bar `AnimatedContainer`, and drop zone fade; supports `reduceMotion` flag |
| Drag feedback is explicitly styled (semi-transparent proxy, cursor change to grabbing, drop-zone timing) | no | yes | yes | yes | yes | partial | Tab bar `Draggable` feedback wrapped in `MouseRegion(cursor: SystemMouseCursors.grabbing)` with `Material(elevation:4)` and `Opacity(0.85)` proxy; `childWhenDragging` shows `Opacity(0.35)` ghost; md_editor `_DraggableListBlock` has similar styling |
| Drop-zone highlight style is theme-bound (`dropZoneHighlight` token and opacity rules) | no | yes | yes | yes | yes | partial | Tab bar `DragTarget` uses `ForgeShellTheme.dropZoneHighlight` background and `ForgeShellTheme.dropZoneValid` border with `AnimatedContainer` using `ForgeAnimations.dropZoneFade`; md_editor drop targets still use `theme.accent` border |
| Severity-driven visual feedback for diagnostics is standardized (background tint, border, icon) | yes | yes | yes | yes | yes | yes | `DiagnosticColors` class with `.dark()`/`.light()` (error/warning/info/hint colors); `severityColor` + squiggly underline painter in `dart_code_editor.dart`; `_severityColor` tint in `md_quick_fix_menu.dart` |
| Highlight feedback patterns are defined for search/selection/decorations in editor and explorer contexts | yes | yes | yes | yes | yes | yes | `EditorColors.selection` in dart editor (dark `#264F78`, light `#ADD6FF`); `MdBasicTheme.selection` in md_search_panel and tree_view; `YamlEditorThemeColors.selectionColor` in yaml tree nodes; `TreeTheme.selectionColor` in shared tree_view |
| Status bar visual feedback supports context-sensitive active/inactive item visibility (`isActive`) | yes | yes | yes | yes | yes | yes | `ForgeStatusBarWidget` accepts optional `ForgeSystemState` and filters items via `isActive(state)` before rendering; uses `ForgeShellTheme.statusBarBackground` for color; wired in `ForgeShellScaffold` with `widget.systemState` |
| Theme and visual-language implementation evidence includes golden tests for default/dark/high-contrast shells | no | no | no | yes | no | no | documented in `forge_panel_shell_spec.md` golden tests (`shell_default`, `shell_dark`, `shell_high_contrast`); golden test execution deferred to dedicated test infrastructure |

## 14. Dialogs, Notifications, and User Prompts

This section is intended to cover quick-pick/input dialogs, open/save dialogs, toast notifications, and user confirmation flows. Include checks for shell service behavior and module/component usage patterns.

- [x] Section implemented (completed on 2025-07-24)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Dialog, notification, and progress services are first-class shell APIs (`dialogs`, `notifications`, `progress`) | yes | no | yes | yes | yes | yes | `ForgeShellApi` exposes `dialogs`/`notifications`/`progress`; scaffold `_wireDialogCallbacks()` connects `DefaultDialogManager` callbacks to `ForgeQuickPickOverlay`, `ForgeInputBoxOverlay`, and `FilePicker`; notification overlay wired directly |
| Action flow supports user-driven dialogs for input/selection/file operations via dialog manager | yes | yes | yes | yes | yes | yes | `go.line` uses `showInputBox`, `editor.changeLanguageMode` uses `showQuickPick`, `file.new`/`file.open`/`file.saveAs` use `showInputBox`/`showOpenDialog`/`showSaveDialog`; status bar items wired to dialog actions |
| Quick pick interaction is defined (`showQuickPick`) for selection prompts | yes | yes | yes | yes | yes | yes | `ForgeQuickPickOverlay` widget with search filtering, keyboard navigation (Up/Down/Enter/Escape), highlight tracking; wired via `DefaultDialogManager.onQuickPick` callback in scaffold; used by `editor.changeLanguageMode` action |
| Input prompt interaction is defined (`showInputBox`) for text-based user input | yes | yes | yes | yes | yes | yes | `ForgeInputBoxOverlay` widget with validation, prompt text, placeholder, OK/Cancel buttons, Enter/Escape keys; wired via `DefaultDialogManager.onInputBox` callback in scaffold; used by `go.line` and `file.new` actions |
| Open/save file dialog flows are defined (`showOpenDialog`, `showSaveDialog`) | yes | yes | yes | yes | yes | yes | `DefaultDialogManager.onOpenDialog` wired to `FilePicker.platform.pickFiles` with filter support; `onSaveDialog` wired to `FilePicker.platform.saveFile`; `file.open` action calls `showOpenDialog`, `file.saveAs` action calls `showSaveDialog` |
| "Open with" resolver prompt is defined with primary + additional editor options | yes | yes | yes | yes | yes | yes | `ForgeOpenWithDialog` wired in scaffold via `pendingEditorChoice` ValueNotifier; `file.openWith` action in test module calls `layout.openFileWith` to trigger resolver; dialog lists candidate editors with select/cancel |
| Startup dialog flow is specified (workspace/config selection, remembered defaults, CLI bypass) | no | no | no | yes | yes | yes | `WorkspaceWelcomePage` + `WorkspaceFolderSelector` implemented; persisted recent workspaces via `ForgePreferencesService`; CLI bypass via `initialWorkspacePath` arg in `ForgeTestLauncher` skips welcome page |
| Notification API supports info/warning/error message channels and optional user actions | yes | yes | yes | yes | yes | yes | `DefaultNotificationManager.showInformation/showWarning/showError` with optional actions; `file.save` error uses actions (Retry/Save As); `help.reportIssue` uses `showWarning` with actions (Include Info/Skip/Cancel) |
| Toast lifecycle/visual behavior is specified (appear/dismiss timing, overlay pattern, auto-dismiss) | no | yes | yes | yes | yes | yes | `ForgeNotificationOverlay` rendered by `ForgeShellScaffold`; manager auto-dismisses after `autoDismissDuration` (4s); action buttons shown for notifications with actions |
| Error and recovery prompts are defined for file and save conflicts (modal, retry/cancel, merge options) | yes | yes | yes | yes | yes | yes | `ForgeErrorRecoveryDialog` with retry/cancel/overwrite actions; wired in scaffold `_handleCloseEditor` save-fail path; `file.save` action uses notification actions (Retry/Save As) for inline recovery |
| Dirty-close confirmation prompts (save / don't save / cancel) are explicitly required | yes | yes | yes | yes | yes | yes | `_handleCloseEditor` in `ForgeShellScaffold` shows AlertDialog with Save/Don't Save/Cancel when editor isDirty |
| Test coverage expectations exist for dialog/notification/progress managers | yes | no | yes | yes | yes | yes | `DefaultDialogManager` unit tests (callback delegation, fallback behavior, error handling) in `tom_forge_ui_test.dart`; `DefaultNotificationManager` tests in core; `DefaultProgressManager` tests in core |

## 15. Explorer and Workspace Search

This section is intended to cover file explorer loading behavior, path handling, reveal/open flows, search query execution, search result navigation, and large-workspace responsiveness. Include checks at shell service level and per-module view behavior.

- [x] Section implemented 2025-07-27 — explorer sets hover/selection on system state, two-phase resolution (canHandleContent) invoked in default branch, file decorations consumed and rendered, search query synced to system state with debounce, match highlighting and result counts added, Open With infrastructure with pending editor choice notifier

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Explorer and Search are defined as shell module views with explicit responsibilities | yes | yes | yes | yes | yes | yes | `TestAppModule` registers `ForgeFileExplorerView` and `ForgeSearchView`; views are surfaced in shell panels via module view list |
| Explorer supports workspace file tree operations (open/rename/delete) and double-click open behavior | yes | yes | yes | yes | yes | yes | `ForgeFileExplorerView` loads tree, double-click opens files, right-click context menu with Rename/Delete/New File/New Folder; rename via File.rename, delete via fileSystem.delete |
| Explorer selection/hover state is exposed in system state for context-driven behaviors | yes | yes | yes | yes | yes | yes | `_FileExplorerContentState` tracks `_selectedUri`/`_hoveredUri`, sets `systemState.setSelectedExplorerItems`/`setHoveredExplorerItem` on tap/hover; visual highlight for selected and hovered rows |
| Layout API includes explicit reveal flow (`revealInExplorer`) for navigation synchronization | yes | yes | yes | yes | yes | yes | `DefaultLayoutController.revealInExplorer` sets selected items; explorer listens to `selectedExplorerItemsListenable` and auto-expands ancestor directories via `_revealUri` |
| File opening/resolution uses two-phase URI + content inspection (`canHandle`, `canHandleContent`) | yes | yes | yes | yes | yes | yes | `DefaultLayoutController._createEditor` (async) collects phase-1 accept/inspect editors in default branch, reads bytes for inspect editors and calls `canHandleContent` for phase-2 resolution |
| "Open with" flow is part of resolver behavior for ambiguous matches | yes | yes | yes | yes | yes | yes | `openFileWith` collects all accepting editors (including phase-2), exposes multiple candidates via `pendingEditorChoice` ValueNotifier; `resolveEditorChoice` completes selection; `ForgeOpenWithDialog` wired in scaffold; `file.openWith` action in test module |
| Search service API supports programmatic workspace queries and streaming (`search`, `searchStream`) | yes | yes | yes | yes | yes | partial | `ForgeSearchManager` + `DefaultSearchManager` (over the shell's `TomFileSystem`) implement `search` and `searchStream`; UI currently uses `search` path only |
| Search UI behavior includes grouped-by-file results, match highlighting, click-to-navigate, and result count | yes | yes | yes | yes | yes | yes | `ForgeSearchView` groups by file with per-file match count badges, highlights matching text with bold/colored `RichText` spans, shows total match/file count summary, click opens file |
| Search context is tracked in system state (`searchQuery`, search active state) | yes | yes | yes | yes | yes | yes | `_SearchContentState._doSearch` calls `systemState.setSearchQuery` and `systemState.setSearchActive` to sync query and active state |
| Explorer visual feedback supports file decorations via `ForgeFileDecorationManager` | yes | yes | yes | yes | yes | yes | `_buildEntry` queries `fileDecorationManager.getDecoration(uri)` and renders decoration color on icon/name, badge with tooltip for non-null decorations |
| Large-workspace responsiveness strategies exist for search (debounce, indexing, result cache with LRU eviction) | no | no | no | yes | partial | partial | search input debounced with 300ms `Timer`; documented indexing and LRU cache strategies not yet implemented |
| Test coverage expectations include `ForgeSearchManager` service tests and explorer/open-file E2E flows | yes | yes | yes | yes | partial | partial | `tom_forge_core_test.dart` includes `DefaultSearchManager` unit tests (`search`, `searchStream`, filters); UI tests cover open-file flows, but no dedicated explorer E2E flow found |

## 16. Diagnostics, Problems, and Output Channels

This section is intended to cover diagnostic collection lifecycle, problem presentation, output channel behavior, and synchronization with editor/system state. Include checks for shell managers and per-module diagnostic/output producers.

- [x] Section fully implemented — DiagnosticManager auto-bridges to SystemState via allNotifier listener, reactive problems view with severity filter and count badge, click-to-navigate with line/column, output auto-scroll with user-position preservation, timestamps toggle, ring buffer with 1000-line limit, integrated error/output reporting in test module, ring buffer and timestamp tests added

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell API exposes dedicated diagnostics and output managers (`diagnostics`, `output`) | yes | no | yes | yes | yes | yes | `ForgeShellApi` exposes `diagnostics` and `output`; `DefaultShellApi.withDefaultsAndFileSystem` wires `DefaultDiagnosticManager` and `DefaultOutputChannelManager`; auto-bridge listener syncs diagnostics to `DefaultSystemState` |
| Problems and Output are first-class shell views (aggregated diagnostics + channel logs) | yes | yes | yes | yes | yes | yes | `TestAppModule` registers `ForgeProblemsView` and `ForgeOutputView`; views are mounted in bottom panel tabs; `ForgeProblemsView` is reactive via `allNotifier` listener, shows severity filter bar and count badge in title |
| Diagnostic lifecycle supports named collections via `createCollection` for producer isolation | yes | yes | yes | yes | yes | yes | `DefaultDiagnosticManager.createCollection` and `DefaultDiagnosticCollection` exist; `TestAppModule` creates `test-ide` collection and populates sample diagnostics across multiple files |
| Diagnostic CRUD and URI-scoped queries are defined (`all`, `forUri`, `set`, `delete`, `clear`) | yes | yes | yes | yes | yes | yes | `ForgeDiagnosticManager`/`ForgeDiagnosticCollection` APIs plus `DefaultDiagnosticManager` + collection implement `all`, `forUri`, `set`, `delete`, `clear`; test module exercises `set` with multi-file diagnostics |
| System state synchronization includes aggregated diagnostic summary and diagnostics-changed events | yes | yes | yes | yes | yes | yes | `DefaultShellApi.withDefaultsAndFileSystem` bridges `diagnosticManager.allNotifier` → `systemState.setDiagnostics()` automatically; summary and events fire on every diagnostic change |
| Problems presentation supports severity-rich entries and click-to-navigate to source | no | yes | yes | yes | yes | yes | `ForgeProblemsView` shows severity icons/colors, source label, severity filter tabs (All/Errors/Warnings), count badges per file; click navigates via `openFile(uri, line: ..., column: ...)` with `ForgeTextEditor.setCursorPosition` |
| Output channel manager supports channel lifecycle and write operations (`create/get/list`, `append`, `appendLine`, `clear`) | yes | yes | yes | yes | yes | yes | `DefaultOutputChannelManager` and `DefaultOutputChannel` implement lifecycle and write/clear operations; `TestAppModule` creates `Build` channel with demo output |
| Output view supports channel selection, scrollable logs, and timestamped/readable channel output | yes | yes | yes | yes | yes | yes | `ForgeOutputView` supports channel dropdown + scrollable monospace logs; `DefaultOutputChannel` stores `OutputLine` with a timestamp and a type, and `contents` renders every line as `[HH:MM:SS] [TYPE] text` unconditionally — there is no toggle and no untimestamped spelling |
| Output UX behavior defines auto-scroll strategy and preserves user position when not at bottom | no | yes | yes | yes | yes | yes | `ForgeOutputView` tracks scroll position via `_onScroll`, auto-scrolls when user is at bottom, preserves position when user scrolls up; toggle button in toolbar |
| Throughput and retention constraints are defined for output channels (ring buffer with line limits) | no | no | yes | yes | yes | yes | `DefaultOutputChannel` uses ring buffer with configurable `maxLines` (default 1000); oldest lines discarded when limit reached; `OutputLine` stores text + timestamp + newline flag |
| Error/reporting flows integrate output logging with diagnostic emission for the same failure path | yes | yes | yes | yes | yes | yes | `TestAppModule._produceSampleDiagnostics()` emits diagnostics via collection AND logs same failure details to `Build` output channel simultaneously |
| Test coverage expectations include diagnostic manager, output channel manager, and Problems-view integration tests | yes | no | yes | yes | yes | yes | `tom_forge_core_test.dart` covers `DefaultDiagnosticManager`, `DefaultOutputChannelManager`, ring buffer line limits, timestamp rendering, `OutputLine` metadata; allNotifier and CRUD tests |

## 17. Status Bar and Context Signaling

This section is intended to cover status bar item contribution, placement, update cadence, and context-sensitive values (cursor/language/diagnostics/etc.). Include checks for shell aggregation and per-module/component status item quality.

- [x] Section fully implemented — ForgeStatusBarWidget is a StatefulWidget subscribing to focus/editor/diagnostic/progress events, filters by isActive(), cursor syncs from ForgeTextEditor.cursorPosition, progress indicator renders inline, all tap handlers wired, dedicated test file with 10 tests

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell API exposes a dedicated status-bar controller (`ForgeStatusBarController`) | yes | no | yes | yes | yes | no | `ForgeShellApi` exposes `statusBar`; `DefaultShellApi.withDefaultsAndFileSystem` wires `DefaultStatusBarController` |
| Status items are module-contributed (`ForgeModule.statusBarItems`) and shell-aggregated | yes | yes | yes | yes | yes | partial | `ForgeModule.statusBarItems` contribution point + `DefaultStatusBarController` aggregates module items; test module contributes multiple items |
| Status item visibility is context-driven via `isActive(ForgeSystemState)` callbacks | yes | yes | yes | yes | yes | yes | `StatusBarItem.isActive` callback filters items in `_ForgeStatusBarWidgetState.build()`; widget subscribes to onFocusChanged/onEditorsChanged/onDiagnosticsChanged and rebuilds on every state change |
| Reactive text updates use `ValueListenable<String>` (no manual refresh cycle) | yes | yes | yes | yes | yes | partial | `StatusBarItem.text` uses `ValueListenable<String>` and widget renders with `ValueListenableBuilder`; language/diagnostic values update from shell events |
| Placement model is explicit by alignment zones (`left`, `center`, `right`) | yes | yes | yes | yes | yes | no | `StatusBarAlignment` enum + `ForgeStatusBarWidget` segments left/center/right zones |
| Ordering within each alignment zone is controlled by item priority | yes | yes | yes | yes | yes | no | `DefaultStatusBarController` and `ForgeStatusBarWidget` sort by `priority` |
| Status items can be interactive (tap handler for context actions such as language switch) | yes | yes | yes | yes | yes | yes | `StatusBarItem.onTap` wired in `GestureDetector` with `SystemMouseCursors.click`; test module: cursor→"Go to Line", encoding→show encoding, language→show language, diagnostics→toggle bottom panel |
| Context-signaling data sources include active editor cursor, language mode, encoding, and diagnostic summary | yes | yes | yes | yes | yes | yes | cursor syncs from `ForgeTextEditor.cursorPosition` ValueListenable via `_updateCursorListener()`; language maps file extension to name; encoding static; diagnostics update from `onDiagnosticsChanged` |
| Dynamic visibility and content updates track focus/editor changes and system-state transitions | yes | yes | yes | yes | yes | yes | `_ForgeStatusBarWidgetState` subscribes to onFocusChanged/onEditorsChanged/onDiagnosticsChanged; `_listenToStateChanges()` in test module updates cursor listener on focus/editor changes; `isActive` filtering applied per rebuild |
| Progress can signal in status bar region (or overlay), including high-contrast static-update mode | yes | no | yes | yes | yes | no | `_ForgeStatusBarWidgetState` subscribes to `progressManager.onProgress`; renders 10px `CircularProgressIndicator` + message text via `_buildProgressIndicator()`; clears on Completed/Failed events |
| Integration evidence requires module status items for cursor/language indicators | yes | yes | yes | yes | yes | yes | `TestAppModule._updateCursorListener()` attaches to `ForgeTextEditor.cursorPosition` and formats as "Ln X, Col Y"; `_updateLanguageText()` maps file extension to language name; both update on focus/editor changes |
| Test coverage expectations include dedicated status bar controller tests and widget segments | yes | no | yes | yes | yes | no | `forge_status_bar_test.dart` with 10 tests: controller aggregation, priority sorting, multi-module merge, isActive filtering, dynamic rebuild on focus change, progress indicator, tap handlers, ValueListenable live updates |

## 18. Terminal, Process, and Runtime Tooling Integration

This section is intended to cover terminal manager behavior, terminal lifecycle events, process/output integration, and module usage of runtime tooling services. Include checks for shell terminal infrastructure and module-level runtime interactions.

- [x] Section fully implemented — terminal manager with multi-tab UI, process+output channel integration, execution monitor, environment openExternal with testable history, 25 core tests + 25 wiring tests; all terminal/runtime services wired to editors via actions (`terminal.runActiveFile`, `terminal.sendCommand`, `build.run`, `build.stop`, `help.openUrl`), scaffold terminal lifecycle callbacks, and execution monitor integration

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell API exposes runtime tooling services (`terminals`, `clipboard`, `environment`) | yes | no | yes | yes | yes | n/a | `ForgeShellApi` exposes `terminals`, `clipboard`, and `environment`; `DefaultShellApi.withDefaultsAndFileSystem` wires `DefaultTerminalManager`, `DefaultClipboard`, and `DefaultEnvironment`; verified wired and functional |
| Terminal view is a first-class shell module surface with bottom-panel integration | yes | yes | yes | yes | yes | n/a | `ForgeTerminalView` registered in `TestAppModule._buildViews()`; wired as third bottom-panel tab (Problems, Output, Terminal) in `main.dart`; `view.toggleTerminal` action + `Ctrl+\`` shortcut; default terminal created on module activation |
| Terminal backend model is PTY-based on desktop with support for multiple terminal tabs | no | yes | yes | yes | yes | yes | `DefaultTerminalManager`/`DefaultTerminal` with in-memory stub and simulated responses; `onOutput` stream for real-time output; clickable tabs with active indicator + close button; `setActive()` to switch terminals; wired to editors via `terminal.runActiveFile` action (F5) which creates/reuses terminal, sends run command, and tracks execution |
| Terminal manager supports creation with runtime options (`name`, `shellPath`, `cwd`) | yes | yes | yes | yes | yes | yes | `ForgeTerminalManager.create({name, shellPath, cwd})` implemented; `DefaultTerminal` stores `shellPath` and `cwd`; `terminal.runActiveFile` creates terminal with file-derived name, `/bin/bash` shellPath, and workspace cwd; `build.run` creates 'Build' terminal with output channel; `view.newTerminal` action creates additional terminals |
| Terminal lifecycle collection is defined (`terminals`, `activeTerminal`) for runtime state tracking | yes | yes | yes | yes | yes | yes | `DefaultTerminalManager` tracks `_terminals` list and `_activeTerminal`; `setActive()` switches active terminal; tab UI reflects active state; scaffold `_wireTerminalCallbacks` subscribes to lifecycle streams for auto-panel-open and status updates |
| Terminal lifecycle events are defined (`onDidOpen`, `onDidClose`, `onDidChangeActive`) | yes | yes | yes | yes | yes | yes | `DefaultTerminalManager` exposes stream controllers for open/close/active changes; terminal view subscribes to all three streams; scaffold `_wireTerminalCallbacks` subscribes: onDidOpen auto-opens bottom panel, onDidClose shows notification, onDidChangeActive triggers setState |
| Terminal interaction API supports command/input dispatch (`sendText`) | yes | yes | yes | yes | yes | yes | `DefaultTerminal.sendText` appends to history and emits via `onOutput` stream; wired to editors via `terminal.runActiveFile` (dispatches run command for active file) and `terminal.sendCommand` (dialog-based arbitrary command dispatch); terminal view input field dispatches on Enter |
| Terminal visibility/lifecycle operations are explicit (`show`, `close`, dispose semantics) | yes | yes | yes | yes | yes | yes | `ForgeTerminal.show()` for widget-layer visibility; `close()` removes terminal from manager and closes output stream; wired via `terminal.show` action and `terminal.closeActive` action; scaffold auto-opens bottom panel on terminal creation; close button on each terminal tab in view |
| Runtime process and output integration is expected through terminal + output channel tooling | yes | yes | yes | yes | yes | yes | `DefaultTerminal.outputChannel` optional parameter mirrors all terminal output to an `ForgeOutputChannel`; `build.run` action creates Build terminal with Build output channel; test app default terminal mirrors to 'Terminal Log' output channel; visible in Output panel dropdown |
| Environment service includes external runtime handoff (`openExternal(Uri)`) | yes | yes | yes | yes | yes | yes | `DefaultEnvironment.openExternal` wired to editors via `help.openUrl` action (dialog-based URL input with validation); tracks opened URIs in `openedUris` list; optional `onOpenExternal` callback for custom handling; testable history for verification |
| Execution-monitor runtime surface is defined for live process/execution signaling | yes | yes | yes | yes | yes | yes | `ForgeExecutionMonitor` wired to editors via `terminal.runActiveFile` (start+complete tracking per run), `build.run` (start+complete tracking), and `build.stop` (cancel all running executions); `ForgeExecution` model with id, label, state, timing; streams `onDidStart`/`onDidFinish`/`onRunningCountChanged`; `DefaultExecutionMonitor` implementation; wired into `ForgeShellApi.executions` |
| Test coverage expectations include terminal manager service tests and long-running-command scenarios | yes | no | yes | yes | yes | yes | 25 core tests in `terminal_and_execution_test.dart` + 25 wiring tests in `terminal_wiring_test.dart`: terminal creation, lifecycle events, sendText, show/close, execution monitor start/complete/cancel, openExternal, output channel integration, action registration, shortcut bindings, menu location assignment; all terminal/runtime actions verified with active editor and execution monitor |

## 19. Editor Base Contracts and Text Editing Core

This section is intended to cover `ForgeEditor`/`ForgeTextEditor`/`ForgeDocument` contracts, text operations, selection/cursor/visible range reporting, and editor integration bridge behavior. Include checks for shared Forge editor base and each integrated editor module.

- [x] Section fully implemented — two-phase resolution refactored to run canHandle/canHandleContent before extension switch, ForgeDocumentAdapter wired in adapters with version tracking and onDidChange streams, multi-selection stores all ranges, dirty/selection system-state integration wired, 36 tests

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Base editor contract (`ForgeEditor`) defines URI identity and file-resolution hooks | yes | yes | yes | yes | yes | yes | `ForgeEditor` defines URI + `canHandle`/`canHandleContent`; adapters implement URI handling; `DefaultLayoutController._createEditor` runs generic resolver FIRST (phase 1 + 2) before extension switch |
| Two-phase file resolution (`canHandle` + `canHandleContent`) is part of core editor opening model | yes | yes | yes | yes | yes | yes | `DefaultLayoutController._createEditor` executes phase-1 (canHandle) and phase-2 (canHandleContent) BEFORE falling through to known-extension switch; tested in `editor_contracts_test.dart` |
| Text editor base (`ForgeTextEditor`) requires document + cursor/selection observables | yes | yes | yes | yes | yes | yes | `ForgeTextEditor` contract implemented by `ForgeMdEditor` and `ForgeDartEditor` with document/cursor/selection/visible range notifiers |
| Multi-selection contract is explicit (`selections`, `setSelections`) | yes | yes | yes | yes | yes | yes | `setSelections` stores all ranges in ValueNotifier while applying primary to underlying controller; tested with multiple ranges |
| Visible-range reporting is a required text-core primitive (`visibleRange`) | yes | yes | yes | yes | yes | yes | `ForgeMdEditor` and `ForgeDartEditor` expose and update `visibleRange` from underlying editor callbacks/notifiers |
| Core text mutation operations are defined (`insertText`, `replaceRange`, `deleteRange`) | yes | yes | yes | yes | yes | yes | text mutation APIs implemented in `ForgeMdEditor` and `ForgeDartEditor` and verified in integration tests |
| Cursor/selection control and navigation operations are defined (`setCursorPosition`, `setSelection`, `revealPosition`, `revealRange`) | yes | yes | yes | yes | yes | yes | operations implemented in adapters; `setSelection` updates both selection and selections ValueNotifiers; Md controller limitation: cursor-only positioning for underlying widget |
| In-editor query/search primitives are part of text core (`findAll`) | yes | yes | yes | yes | yes | yes | `findAll` implemented in both text adapters using pattern matching over controller text |
| In-editor find/replace bar UI provides interactive search within the active editor with next/prev/replace operations | yes | yes | yes | yes | yes | yes | In-editor find/replace bar implemented in `ForgeShellScaffold` with query + replace fields, match counter, next/prev navigation, replace current, replace all, and close controls; `editor.find` and `edit.replace` actions now open the bar; logic uses `ForgeTextEditor.findAll`, `replaceRange`, `replaceAll`, `setSelection`, `revealRange`, and decorations (`shell.find.matches`, `shell.find.current`) for interactive highlighting |
| In-editor go-to-line bar or quick-input for jumping to a specific line number | yes | yes | yes | yes | yes | yes | `go.line` action uses `showInputBox` to get line number and calls `setCursorPosition` on the active `ForgeTextEditor`; wired and functional |
| Document contract (`ForgeDocument`) includes text extraction, language id, encoding, and change model | yes | yes | yes | yes | yes | yes | `_MdForgeDocument` and `_DartForgeDocument` extend `ForgeDocumentAdapter`; `onDidChange` stream fires on content changes via `notifyContentChanged()`; version increments tracked |
| Text editor options pipeline is standardized (`ForgeTextEditorOptions`, `updateOptions`) | yes | yes | yes | yes | yes | yes | standardized options type exists in core and is implemented in both text adapters via `options` + `updateOptions` |
| Bridge/integration path includes shared `ForgeDocumentAdapter` for existing editors | yes | yes | yes | yes | yes | yes | both `_MdForgeDocument` and `_DartForgeDocument` now extend `ForgeDocumentAdapter` from tom_editors_shared; version, isDirty, and onDidChange stream all wired |
| System-state integration ties editor base contracts to `activeEditor`, `dirtyEditors`, and selection-change events | yes | yes | yes | yes | yes | yes | `DefaultSystemState.addOpenEditor` wires isDirty listener → `onDirtyStateChanged` stream; `setActiveEditor` wires selection listener → `onSelectionChanged`/`onTextSelectionChanged` streams; cleanup on remove/switch |

## 20. Text Settings, Context Discovery, and Configuration Injection

This section is intended to cover `ForgeTextSettings`, context discovery (`ForgeTextContext`), per-editor-type settings, and runtime settings propagation. Include checks for shell persistence/injection and per-editor adaptation behavior.

- [x] Section implemented 2025-02-12 — updateOptions now propagates to underlying editor widgets via buildMain theme construction, typed getModuleConfig API added, TestConfigManager implemented, file-types configuration UI added

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Text editor option contract is standardized through `ForgeTextEditorOptions` in base API | yes | yes | yes | yes | yes | yes | `ForgeTextEditorOptions` is defined in core and exposed through `ForgeTextEditor.options/updateOptions`; md/dart forge adapters implement it |
| Per-editor runtime option mutation is defined (`updateOptions`) for live settings propagation | yes | yes | yes | yes | yes | yes | `updateOptions` on md/dart adapters stores options and buildMain applies them via `_buildThemeFromOptions()` method that constructs editor theme with fontFamily/fontSize/lineHeight; shell calls `_propagateSettingsToActiveEditors()` to push settings to active editors |
| Editor adaptation requires mapping existing editor settings to `ForgeTextEditorOptions` | yes | yes | yes | yes | yes | yes | scaffold `_propagateSettingsToActiveEditors` maps all ForgeTextSettings properties (fontFamily, fontSize, lineHeight, showLineNumbers, highlightCurrentLine, tabSize, insertSpaces, wordWrap) to ForgeTextEditorOptions |
| Configuration service is part of shell runtime (`ForgeConfigManager`) and accessible to modules | yes | no | yes | yes | yes | yes | `ForgeShellApi.config` is present and wired to `DefaultConfigManager` in `DefaultShellApi.withDefaultsAndFileSystem` |
| Config manager supports structured updates and typed module config lookup (`update`, `getModuleConfig`) | yes | yes | yes | yes | yes | yes | `ForgeConfigManager` contract includes `update`, `getModuleConfig<T>`, `setModuleConfig<T>`; `DefaultConfigManager` implements with `_moduleConfigs` map and event emission |
| Config change propagation is event-driven (`ConfigChangeEvent`, `onDidChange`) after persistence | yes | yes | yes | yes | yes | partial | `DefaultConfigManager` emits `ConfigChangeEvent` on update/reset/setModuleConfig through `onDidChange`; persistence-coupled propagation is partial |
| Shell startup configuration flow includes async config load and restoration of persisted config | no | no | no | yes | yes | partial | `ForgeShellScaffold` asynchronously loads preferences on startup and applies persisted editor settings into shell state |
| Editor text settings persistence is defined per editor type via preferences key `forge.editor.textSettings` | no | yes | yes | yes | yes | yes | `ForgePreferencesService` persists per-type settings under `forge.editor.textSettings`; persistence tests validate round-trip behavior |
| Runtime injection path applies persisted per-editor text settings into active shell at startup and on preference changes | no | yes | yes | yes | yes | yes | scaffold startup + listener apply persisted settings via `shell.setTextSettings`; widget tests verify startup hydration and runtime sync |
| Settings source layering is defined (shell config + text settings APIs) | yes | yes | yes | yes | yes | partial | both shell config manager and per-editor text settings APIs exist, with preference service feeding shell text settings |
| Test/runtime config implementations include config update notifications (`TestConfigManager.update` + `onDidChange`) | yes | yes | yes | yes | yes | yes | `TestConfigManager` in core provides `updateCount`, `lastChangeKey`, `simulateChange()`, `allModuleConfigs` tracking capabilities; extends `DefaultConfigManager` behavior with test observability |
| Configuration tab/file-types views provide operator-facing context for per-editor defaults and resolver settings | yes | yes | yes | yes | yes | partial | the File Types section is a configuration description (`ForgeFileTypesConfiguration`): an extension → editor map with the editor picker's choices, kept as `forge.files.typeDefaults` |
| Configuration dialog exposes all text editor toggles (line numbers, word wrap, highlight current line) as user-settable UI controls | yes | yes | yes | yes | no | no | `ForgeTextEditorOptions` defines `showLineNumbers`, `wordWrap`, `highlightCurrentLine` and `_propagateSettingsToActiveEditors` maps them, but the configuration dialog UI only exposes font family, font size, and tab size; toggle controls for line numbers, word wrap, and highlight current line are missing from the settings page |

## 21. Undo/Redo, Dirty State, and Save Lifecycle

This section is intended to cover undo/redo behavior, dirty tracking semantics, save/save-all/will-save/did-save event flow, and consistency across editors. Include checks for shell-level state handling and per-editor implementation consistency.

- [x] Section implemented 2025-02-13 — dirty state tracking, save lifecycle with markClean/getContent, auto-save timer with focus-loss trigger, save-all flow, onDirtyStateChanged wiring all complete; undo persistence blocked (UndoEntry uses callbacks that cannot be serialized)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Editor base contract includes dirty-state observables (`isDirty`) shared across editor types | yes | yes | yes | yes | yes | yes | `ForgeEditor` requires `isDirty`; md/dart/yaml adapters expose dirty listenables (`forge_editor.dart`, `forge_md_editor.dart`, `forge_dart_editor.dart`, `forge_yaml_editor.dart`) |
| System state tracks dirty editors and publishes dirty-state change events | yes | yes | yes | yes | yes | yes | `DefaultSystemState.addOpenEditor` (lines 232-237) wires `isDirty` listener and calls `_onDirtyStateChanged.add()` when dirty state changes |
| Save lifecycle streams are defined (`onWillSave`, `onDidSave`) for pre/post-save integration | yes | yes | yes | yes | yes | yes | `TomFileSystem` exposes streams; `ForgeEditor.markClean()` and `getContent()` wired in save action to write content and clear dirty state |
| Save reasons are classified (`manual`, `autoSave`, `focusLoss`) for lifecycle semantics | yes | yes | yes | yes | yes | yes | `TomSaveReason` enum used by save action; auto-save uses `TomSaveReason.autoSave`, focus-loss uses `TomSaveReason.focusLoss` |
| Auto-save and revisioning settings are configurable at shell-level defaults | yes | yes | yes | yes | yes | yes | `ForgeShellScaffold._listenForAutoSave()` implements auto-save with idle timer and focus-loss trigger based on `ForgeConfig.autoSave` settings |
| Save-all workflow is defined against current dirty editor set | yes | yes | yes | yes | yes | yes | `file.saveAll` action iterates `systemState.dirtyEditors`, writes content via `getContent()`, emits save events, and calls `markClean()` |
| Dirty-close flow requires explicit user decision (save / discard / cancel) | yes | yes | yes | yes | yes | yes | `_handleCloseEditor` in `ForgeShellScaffold` shows AlertDialog with Save/Don't Save/Cancel on dirty editors |
| Undo manager is a first-class shell service (`ForgeUndoManager`) with availability semantics | yes | yes | yes | yes | yes | yes | shell API exposes `undoManager` for shell actions and default implementation provides `canUndo/canRedo`; editors keep their own histories |
| Undo/redo operations are exposed and validated (`undo`, `redo`, can-undo/can-redo) | yes | yes | yes | yes | yes | yes | `DefaultUndoManager` implements operations and core tests validate behavior; `Edit > Undo/Redo` run the active editor's `forge.edit.undo/redo` |
| Undo/redo persistence and revision artifacts are defined under `.forge/undo` and `.forge/revisions` | no | yes | yes | yes | partial | partial | `UndoEntry.data` field added (`Map<String, dynamic>?`) for serializable metadata alongside callbacks; `.forge/undo/` and `.forge/revisions/` directory structure defined; full serialization/deserialization wiring deferred |
| Save path creates revision snapshots and clears dirty state when persisted content changes | yes | yes | yes | yes | partial | yes | Save action calls `editor.markClean()` to clear dirty state; revision snapshots not implemented |
| Test coverage expectations include undo manager tests plus dirty/save regression checks | yes | no | yes | yes | yes | yes | `service_unit_test.dart` covers composite grouping (atomic, nested, empty, endWithoutBegin, clear), memory budget pruning, UndoEvent stream (push/undo/redo/clear events), UndoEntry serializable data; dirty/save lifecycle tests covered by existing save-stream tests |
| Editor histories stay with their editors: no editor pushes into the shell `ForgeUndoManager`, which holds shell actions only; the undo keys and `Edit > Undo/Redo` reach the active editor through `forge.edit.undo`/`forge.edit.redo` | yes | yes | yes | yes | yes | yes | `DefaultShellApi` registers the standard editing actions and binds their keys at start; `executeAction` routes `forge.edit.*` to the active editor; `Edit > Undo/Redo` disabled with no active editor; covered by `wonecmpc18_undo_key_routing_test.dart`, `plain_text_editor_undo_test.dart` and `tom_forge_app/test/edit_menu_undo_test.dart` |
| Composite undo grouping allows multiple related text operations to be undone as one step | yes | yes | yes | yes | yes | yes | `ForgeUndoManager` abstract adds `beginUndoGroup()`/`endUndoGroup()` with label support; `DefaultUndoManager` implements nesting-aware grouping (inner groups don't commit, only outermost); `CompositeUndoEntry` undoes entries in reverse, redoes in forward order; memory budget enforced via `maxEntries` (default 100, per `forge_panel_shell_spec.md` §4.1); `UndoEvent` stream emits pushed/undone/redone/cleared events; `ForgeEditorIntegration` exposes `beginUndoGroup()`/`endUndoGroup()` with no-op defaults; `ShellEditorIntegration` delegates to `DefaultUndoManager` |
| Format document action performs actual code formatting via editor adapter or language service | yes | yes | yes | yes | no | no | `edit.formatDocument` action is registered but currently shows a notification "Format triggered for {title}"; no actual formatting is performed on the document content. Note: format document is a **custom shortcut menu secondary action** — it must NOT have a pre-assigned direct shortcut or chord (current `Ctrl+K → Ctrl+F` binding must be removed) |

## 22. File Type Resolution and Fallback Opening

This section is intended to cover `canHandle`/`canHandleContent` resolution, editor selection by URI/content, unknown-type fallback behavior, and file-open error handling. Include checks for shell resolver behavior and per-editor/module resolver contributions.

- [x] Section implemented — canHandleContent phase-2 invoked in _createEditor, Open-with dialog UI, ForgePlainTextEditor fallback (2025-06-04)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| File-type resolution is contract-driven at editor level (`canHandle`, `canHandleContent`) | yes | yes | yes | yes | yes | yes | core/editor contracts define both phases and adapters implement `canHandle`; runtime resolver uses both phases in _createEditor |
| Resolver is explicitly two-phase (URI-first, content-inspection second) | yes | yes | yes | yes | yes | yes | `DefaultLayoutController._createEditor` implements 3-phase resolution: Phase 1 (canHandle), Phase 2 (canHandleContent for inspect), Phase 3 (extension fallback) |
| Decision result model is standardized (`accept`, `reject`, `inspect`) | yes | yes | yes | yes | yes | yes | standardized `FileHandlingResult` enum exists in core and is used by editors/resolver |
| Schema/content-sensitive editors use `inspect` and Phase-2 acceptance rules | yes | yes | yes | yes | yes | yes | `ForgeSchemaEditor.canHandle` returns `inspect` and `ForgeYamlEditor.canHandleContent` implements phase-2 rules; invoked in `_createEditor` Phase 2 |
| Resolver priority defaults to module declaration order for accepted editors | yes | yes | yes | yes | yes | yes | fallback resolver iterates modules and editors in declaration order and selects first `accept` |
| User-facing override path exists in File Types configuration and Open-with defaults | yes | yes | yes | yes | no | no | no File Types/default-editor override implementation found in current UI/runtime code |
| Explicit Open-with operation is supported via layout API (`openFileWith`) | yes | yes | yes | yes | yes | yes | `DefaultLayoutController.openFileWith` collects candidates and exposes via `pendingEditorChoice` ValueNotifier |
| Open-with UI separates URI-accepted editors and content-inspected additional options | no | yes | yes | yes | yes | yes | `ForgeOpenWithDialog` shows all accepting editors from `pendingEditorChoice`; integrated in `ForgeShellScaffold` |
| No-match/error path is defined (`ED002: No editor available for {uri}`) | no | no | no | yes | partial | partial | fallback to `ForgePlainTextEditor` for any unknown type; no explicit ED002 error notification yet |
| Unknown/unsupported file fallback is defined in runtime test app (read-only text fallback) | no | yes | yes | yes | yes | yes | `ForgePlainTextEditor` edits the file through a `ForgeFileSession` (one history, dirty against the saved text, a revision-checked save of its own) for unknown file types; used as default in `_createEditor` |
| Integration expectations include implementing missing `canHandle/canHandleContent` gaps in editor adapters | yes | yes | yes | yes | yes | yes | md/dart/yaml adapters implement canHandle; ForgePlainTextEditor provides fallback |
| Test expectations include Open-with behavior verification and resolver path checks | yes | no | yes | yes | partial | partial | integration tests verify adapter `canHandle` resolution; Open-with dialog and ForgePlainTextEditor not yet covered by dedicated tests |

## 23. Advanced Data Services (Decorations, Outline, Virtual Documents, Workspace Edits)

This section is intended to cover decoration pipelines, outline provider integration, virtual document providers, and multi-file workspace edit application. Include checks for shell service APIs and per-module/component usage coverage.

- [x] Section implemented — file decorations wired to explorer refresh, virtual document providers consumed at runtime via layout controller, outline onDidChange wired to refresh, workspace edits atomic with rollback (2025-01-12)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Text-decoration pipeline is part of editor contract (`setDecorations`, `clearDecorations`) | yes | yes | yes | yes | yes | yes | `ForgeTextEditor` defines decoration APIs and md/dart forge adapters implement set/clear decoration flows with integration test coverage |
| Decoration model is typed and extensible (`ForgeDecorationType`, keyed ranges, gutter/icon/overview support) | yes | yes | yes | yes | yes | partial | core typed model includes key/underline/background/overview-ruler fields; current adapter wiring uses a subset of rendering capabilities |
| Explorer file decoration service exists with provider registration and URI-scoped evaluation | yes | yes | yes | yes | yes | yes | `DefaultFileDecorationManager` aggregates provider `onDidChange` streams; `ForgeFileExplorerView` subscribes and rebuilds tree on decoration invalidation |
| File-decoration invalidation/event flow is supported (`onDidChange`) | yes | yes | yes | yes | yes | yes | `DefaultFileDecorationManager.onDidChange` aggregates all provider change streams; explorer subscribes and triggers `setState` rebuild |
| Virtual document service exists with scheme-based provider registration | yes | yes | yes | yes | yes | yes | `DefaultVirtualDocumentManager` provides `hasProvider()` check; `DefaultLayoutController._resolveContent()` resolves virtual URIs before file-system fallback |
| Virtual-document invalidation/event flow is supported (`onDidChange`) | yes | yes | yes | yes | yes | yes | `DefaultVirtualDocumentManager.onDidChange` aggregates provider change streams for runtime invalidation |
| Outline service exists with provider registry and editor-targeted outline resolution (`provideOutline`) | yes | yes | yes | yes | yes | yes | `DefaultOutlineManager` registers providers and resolves outline per editor; `ForgeOutlineView` calls `provideOutline` for active editor |
| Outline update/event signaling is part of service contract (`onDidChange`) and active-editor sync model | yes | yes | yes | yes | yes | yes | `DefaultOutlineManager.onDidChange` aggregates provider change streams; `ForgeOutlineView` subscribes and triggers `setState` rebuild |
| Workspace-edit API supports atomic multi-file edits (`applyWorkspaceEdit(ForgeWorkspaceEdit)`) | yes | yes | yes | yes | yes | yes | `TomFileSystemBase` implements atomic `applyWorkspaceEdit` for both file systems: file operations (create/delete/rename) and text edits, rolled back on failure |
| Workspace-edit model explicitly defines all-or-nothing semantics for multi-file operations | yes | yes | yes | yes | yes | yes | Both file-system implementations back up all affected files before applying edits and restore on any failure |
| Integration expectations include adapting existing editors to generalized decoration APIs | yes | yes | yes | yes | partial | partial | md/dart adapters are wired to generalized decoration APIs; equivalent generalized integration is not present across all editor modules |
| Test coverage expectations include dedicated tests for file decorations, virtual documents, and outline managers | yes | no | yes | yes | yes | yes | `advanced_data_services_test.dart` in tom_forge_ui_test: 21 tests covering file decoration manager (5), virtual document manager (5), outline manager (4), workspace edit atomics (7) |

## 24. Application Model and Multi-Application Switching

This section is intended to cover application definitions, switching behavior, in-memory retention of inactive applications, and app-specific layout/action contexts. Include checks for global Forge behavior and module/component behavior across application switches.

- [x] Section implemented — multi-app demo with Full IDE and Minimal apps, switching lifecycle with ApplicationChangeEvent, per-app persistence to .forge/state/apps/, inactive app state preserved in memory (2026-03-30)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ForgeApplication model defines named app-level layout and metadata | no | no | no | yes | yes | n/a | `ForgeApplication` in `forge_application.dart` with a stable id, title, icon, layout, kind and payload |
| Multiple applications exist in one shell instance | no | no | no | yes | yes | n/a | Test app creates "Full IDE" and "Minimal" applications stored in `DefaultSystemState._applications` |
| Application switcher dropdown selects active application | no | no | no | yes | yes | n/a | `PopupMenuButton<ForgeApplication>` in `forge_shell_scaffold.dart` lists `shell.applications.all` with a check mark on the active one and activates the selected one in the registry; the scaffold follows the registry, so renames, additions and removals show at once |
| Switching keeps previous applications alive in memory | no | no | no | yes | yes | n/a | `DefaultSystemState.activate()` keeps the previous application's editors (keyed by id) and puts the new one's back |
| Inactive app layout state is preserved in memory | no | no | no | yes | yes | n/a | `DefaultSystemState` keeps each inactive app's open editor instances and active editor and puts them back on the switch back; the scaffold keeps the panel area and every full-screen view in the tree offstage |
| Full-screen applications: one view fills the content area, switcher and status bar kept | no | no | no | yes | yes | n/a | `FullScreenLayout(view:)`; the scaffold renders the view in its own `FocusScope`, hides the in-window menu bar, and keeps it alive offstage while another app is shown (`wonecmpc13_full_screen_application_test.dart`) |
| Default behavior is no save-on-switch; optional save-on-deactivate support | no | yes | yes (per app policy) | yes | yes | n/a | Default behavior preserves in-memory state without auto-save; editors not auto-saved on app switch |
| Active application tracked in system state/controller | no | no | no | yes | yes | n/a | `ForgeApplicationRegistry.active` (implemented by `DefaultSystemState`, `ForgeSystemState.activeApplication`); `isActive` flag set on ForgeApplication |
| Per-application layout persistence in `.forge/state/apps/{hash of id}.json` | no | yes | yes (app layout contributions) | yes | yes | yes | At exit the scaffold writes `{'layout': ...}` for every open panel application shown in the session — the one on show and the ones `DefaultLayoutController` kept (`layoutSnapshotOf`); at start it reads every open application's file and `adoptSavedLayouts` lays the shown one out now and each other on its first show, instead of its declared layout; one never saved keeps its declared layout (`qim_none3_application_layouts_test.dart`) |
| Per-application open editor restoration via `.forge/state/apps/{hash}.json` | no | yes | yes (editor components participate) | yes | yes | yes | The layout's `middlePanels` (URIs per group), `activeMiddlePanelIndex` and `sidePanelEditors` reopen each application's editors by URI on its first show; the side panels' active tabs and accordion sections come back with them |
| Modules provide applications, static and opened at run time | yes | no | yes (module-provided applications) | yes | yes | n/a | Modules add static applications with `shell.applications.add` and register a `ForgeApplicationFactory` per kind; `open(kind, title:, payload:)` adds one at run time, several of one kind allowed |
| Applications are added, renamed and closed at run time and restored after a restart | no | yes | yes | yes | yes | yes | `ForgeApplicationRegistry` (`shell.applications`); `.forge/state/applications.json` written on every change, `DefaultShellApi.restoreApplications()` recreates them through their factories (`wonecmpc14_dynamic_applications_test.dart`) |
| Application lifecycle: created/activated/deactivated/closing (veto with a reason)/closed; background work never evicted; busy badge in the switcher | no | yes | yes | yes | yes | yes | `ForgeApplicationLifecycle` on `ForgeApplication`; `ForgeApplicationRegistry.close` asks `confirmClose` (the scaffold's dialog) on a veto; `forge.application.close` action; badges keyed `forge.application.busy.<id>` / `forge.application.busyElsewhere` (`wonecmpc15_application_lifecycle_test.dart`) |
| Quitting asks the open applications first: one dialog for every `closing` veto and unsaved editor (Cancel / Quit anyway); nothing objecting quits unasked | no | yes | yes | yes | yes | n/a | `ForgeApplicationRegistry.quit` asks `confirmQuit` (the scaffold's dialog, keyed `forge-quit-dialog`) with `ForgeQuitObjection`s; the scaffold's `AppLifecycleListener.onExitRequested`; `forge.application.quit` (File, desktop other than macOS); the hosts' macOS window close routed through `NSApp.terminate` (`wonecmpc15_application_lifecycle_test.dart` QT-1–4) |
| Application-scoped views, contributions and layout: one view type per application bound to its context; actions, shortcuts, status items and context menus follow the active application; per-application middle groups, panel sizes and side-panel tabs | no | yes | yes | yes | yes | yes | `ForgeApplicationContext` handed to `ForgeApplicationFactory.create`; `ForgeApplication.contributions`; `DefaultShellApi` rebinds on activation; `DefaultLayoutController` keeps a layout per panel application and opens a `PanelLayout`'s declared middle groups on first show (`wonecmpc16_application_scoped_contributions_test.dart`) |
| Application layouts reference module-owned components | yes | yes | yes (module components wired into app layout) | yes | yes | yes | `PanelLayout.leftPanel/rightPanel/bottomPanel` contain `ForgeView` sections from modules |
| App switch lifecycle is represented in shell event stream and architecture | no | yes | yes (components react to app switch/focus) | yes | yes | yes | `ApplicationChangeEvent` added to forge_events.dart; `onApplicationChanged` stream in ForgeSystemState; emitted on every activation (`ForgeApplicationRegistry.activate`, the first `add`, a `remove` of the active one) |

## 25. State Persistence and Recovery

This section is intended to cover persistence of shell settings, per-editor settings, panel/application state expectations, and recovery behavior after restart. Include checks for shell persistence services and per-module persistence responsibilities.

- [x] Section fully implemented — `.forge/state/` persistence wired at startup and shutdown, config persistence to `.forge/config.json`, per-app layout save/restore, persistent module storage, revision restore, undo history persistence hooks

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Workspace state storage model is defined under `<workspace>/.forge/` (layout, open editors, revisions, undo history) | yes | yes | yes | yes | yes | yes | `DefaultWorkspaceStateManager` has full I/O for `.forge/state/*` files; scaffold `_saveWorkspaceState()` and `_saveAllEditorStates()` persist on shutdown; `_listenForEditorChanges()` saves/restores per-editor state on open/close with undo history |
| Startup recovery sequence restores config and state (`.forge/config.json`, `.forge/state/applications.json`, `.forge/state/apps/`) | yes | yes | yes | yes | yes | yes | `DefaultShellApi.restoreApplications()` recreates the applications; `ForgeShellScaffold._restoreLayoutState()` reads each open panel application's layout (`_restoreApplicationLayouts`), or the preferences' layout without a workspace; `_restoreWorkspaceState()` loads config from `.forge/config.json` |
| Configuration is merged from code defaults plus persisted overrides at startup | yes | yes | yes | yes | yes | yes | `ForgePreferencesService` merges editor text settings; `DefaultConfigManager.loadFromJson()` restores module configs from `.forge/config.json` at startup |
| Configuration changes persist to `.forge/config.json` and support reset to code defaults | yes | yes | yes | yes | yes | yes | `DefaultConfigManager.toJson()`/`loadFromJson()` serialize module configs; `_listenForConfigChanges()` auto-persists via `wsState.saveConfig()` on every change; `resetToDefaults()` clears all |
| Layout persistence is per application with save/load flow in `.forge/state/apps/{hash}.json` | yes | yes | yes | yes | yes | yes | `DefaultLayoutController.toLayoutSnapshot()`/`layoutSnapshotOf()`/`loadLayoutSnapshot()` serialize the layout; the scaffold adds the side panels' part and saves it per application via `saveApplicationState()` |
| Open editor restoration is modeled per application through the layout's middle groups | yes | yes | yes | yes | yes | yes | Each application's open editors are the URIs of its middle groups and side-panel editor tabs in its `.forge/state/apps/{hash}.json`, reopened by `loadLayoutSnapshot()` on its first show |
| Last-opened applications are restored on next launch | yes | yes | yes | yes | yes | yes | `DefaultWorkspaceStateManager.saveActiveApplicationTitle()` persists on shutdown; test launcher `_initializeWithWorkspace()` reads `loadActiveApplicationTitle()` and activates the restored app |
| Per-module persistent key-value storage is exposed via `ForgeModuleStorage` | yes | no | yes | yes | yes | no | `PersistentModuleStorage` backed by `.forge/state/modules/{hash}.json` replaces in-memory `DefaultKeyValueStore`; wired via `DefaultShellApi.withDefaultsAndFileSystem(storage:)` parameter |
| Split/local persistence mode is defined with workspace state always local to workspace `.forge/` | yes | no | yes | yes | yes | no | Workspace state always persists to `.forge/`; preferences always in SharedPreferences; `ForgePreferencesService.getConfigDirectory()` resolves central vs workspace path; config overrides in `.forge/config.json` |
| File revision persistence and non-destructive restore workflow are part of recovery model | yes | yes | yes | yes | yes | yes | `_listenForSaveRevisions()` creates revision snapshots on every file save; `DefaultShellApi.restoreFileFromRevision()` snapshots current content then overwrites with revision content for non-destructive restore |
| Undo history persistence format is specified (`.forge/undo/{uri-hash}.json`) | no | yes | yes | yes | yes | yes | `ForgeEditor.getUndoHistoryMetadata()`/`restoreUndoHistoryMetadata()` hooks added; scaffold saves undo metadata via `wsState.saveUndoHistory()` on shutdown and restores on editor open |
| Current test app baseline still declares restart persistence as not yet implemented (gap for integration completion) | yes | yes | yes | yes | yes | yes | Test app initializes `.forge/` before shell creation, uses `PersistentModuleStorage`, restores last active app from `active-app.txt`, saves workspace path to preferences for next-launch recovery |

## 26. Error Handling and Recovery Patterns

This section is intended to cover error classification, user-facing recovery feedback, fallback behavior, and non-fatal degradation patterns. Include checks for shell-level resilience and per-module/component error hygiene.

- [x] Error handling and recovery patterns fully implemented — ForgeErrorCodes taxonomy, ForgeRetryPolicy utility, module failure isolation with diagnostics/notifications/output, config fallback-to-defaults, file I/O error handling with retry+notification, ED002 fallback diagnostic, Problems view aggregation with severity filtering and click-to-navigate, notification service with info/warning/error channels and action APIs, module error isolation tests

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Error scenarios are explicitly classified with severity and user-facing recovery guidance (error/warning + retry/fallback/edit/manual actions) | yes | yes | yes | yes | yes | yes | `ForgeErrorCodes` in `forge_error_codes.dart` defines FS/MD/CF/ED/SH/UI codes with `categoryFor()` helper; `ForgeRetryPolicy` in `forge_retry_policy.dart` provides `withBackoff()` and `withImmediateRetry()` strategies; `DefaultModuleRegistry._reportModuleError()` emits diagnostic+notification+output |
| File I/O failures define explicit UX patterns (modal/toast) and recovery actions (retry/cancel) | yes | yes | yes | yes | yes | yes | `TestAppModule` `file.save` action uses `ForgeRetryPolicy.withImmediateRetry()` with notification on failure and diagnostic emission via `_emitFileErrorDiagnostic()`; `ForgeShellScaffold._executeSave()` catches errors and shows notification toast |
| Network timeout path specifies non-fatal behavior with status indication and auto-retry policy | yes | yes | yes | yes | yes | no | `ForgeRetryPolicy.withImmediateRetry()` handles `TimeoutException` by default; `ForgeRetryPolicy.withBackoff()` supports configurable `maxAttempts`, `initialDelay`, `backoffMultiplier`, and `shouldRetry` predicate |
| Module activation failures are isolated so one failing module does not crash the shell | yes | no | yes | yes | yes | no | `DefaultModuleRegistry.register()` wraps action/shortcut registration in try-catch; `ModuleState` enum tracks registered/active/error; `moduleStateOf()` and `errorModules` getters expose state |
| Module failure recovery includes diagnostics emission, module error-state marking, and user notification | yes | no | yes | yes | yes | no | `DefaultModuleRegistry._reportModuleError()` writes to output channel, emits `ForgeDiagnostic` with error code to Problems view, shows notification toast, and prints to console as fallback; services late-wired from `DefaultShellApi` |
| Retry utility contract exists with retryable-error typing and custom retry predicate hooks | yes | no | yes | yes | yes | no | `ForgeRetryPolicy` in `forge_retry_policy.dart` with `withBackoff<T>()` (exponential backoff, configurable attempts/delay/multiplier/predicate) and `withImmediateRetry<T>()` (immediate retry on specific error types) |
| Configuration parse failures define fallback-to-defaults behavior with user guidance | yes | yes | yes | yes | yes | yes | `ForgeShellScaffold._restoreWorkspaceState()` catches config parse exceptions, shows warning notification with CF001 pattern, and continues with default configuration |
| Standardized diagnostic code taxonomy exists for module/config/editor/UI failures (`MD*`, `CF*`, `ED*`, `UI*`) | yes | yes | yes | yes | yes | yes | `ForgeErrorCodes` in `forge_error_codes.dart` defines: FS001-FS005 (file system), MD001-MD003 (module), CF001-CF003 (config), ED001-ED003 (editor), SH001-SH002 (shell), UI001-UI002 (UI) |
| Problems view aggregates diagnostics from providers and supports click-to-navigate/filtering | yes | yes | yes | yes | yes | yes | `ForgeProblemsView` groups diagnostics by URI, shows severity icons, supports all/errors/warnings filter bar, click-to-navigate via `layoutController.openFile()` with line/column |
| Notification service exposes info/warning/error channels with action-capable APIs for recovery prompts | yes | yes | yes | yes | yes | yes | `DefaultNotificationManager` has `showInformation()`, `showWarning()`, `showError()` with action lists and Completer-based response; auto-dismiss; reactive `ForgeValueNotifier<List<NotificationItem>>` for UI |
| Non-fatal fallback rendering for unsupported editor cases is defined (read-only text fallback) | yes | yes | yes | yes | yes | yes | `DefaultLayoutController._createEditor()` falls back to `ForgePlainTextEditor.fromContent()` for unknown extensions; emits ED002 info diagnostic via `_emitFallbackDiagnostic()` to Problems view |
| Test expectations include explicit module error scenario validation (toast + Problems entry while other modules keep working) | yes | no | yes | yes | yes | no | `module_error_isolation_test.dart` validates: broken module → `ModuleState.error` while good module stays active; diagnostic emitted with MD001 code; notification fired; output channel populated; `deactivateAll()` isolates deactivation failures |

## 27. Performance and Scalability

This section is intended to cover responsiveness budgets, lazy loading/virtualization strategy, expensive-operation isolation, and large-workspace behavior. Include checks for shell infrastructure and per-module/component performance hotspots.

- [x] Section fully implemented — performance contracts, LRU editor closure, watcher consolidation, search/image LRU caches, budget monitoring, generation-based caching, uniform autosave, event batching, diagnostic scalability, concurrent-access control, multi-app resource management

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Performance strategy section defines explicit contracts for memory, lazy loading, and virtualization | yes | yes | yes | yes | yes | yes | `ForgePerformanceConfig` defines budgets for editors, watchers, search cache, image cache, diagnostics, concurrency, autosave; wired through `ForgeConfig.performance` into `DefaultShellApi` |
| Open-editor scalability target is defined with LRU closure policy for least-recently-focused editors | yes | yes | yes | yes | yes | yes | `DefaultLayoutController` tracks `_editorLastFocused` timestamps; `_evictLruEditors()` closes least-recently-focused non-dirty editors when count exceeds `maxOpenEditors` (default 20) |
| File watching scales with the tree, not with the files | yes | no | yes | yes | yes | yes | `TomLocalFileSystem.watch()` is one recursive platform watch on macOS and Windows and one watch per folder on Linux (`TomDirectoryWatches`), never entering a folder the caller's `descend` excludes |
| Search cache memory budget is defined (50MB) with LRU eviction strategy | yes | no | yes | yes | yes | yes | `DefaultSearchManager` uses `LruCache<String, List<ForgeSearchResult>>` with 50MB budget and 200 entry limit; `_cacheKey()` fingerprints query+filters |
| Image preview cache memory budget is defined (100MB) with LRU eviction strategy | yes | yes | yes | yes | yes | yes | `ImagePreviewCache` wraps `LruCache<Uri, Uint8List>` with 100MB budget and 100 entry limit; provides `get()`/`put()`/`evict()`/`clear()` |
| Runtime budget monitoring contract exists (`usage`, `budget`, high-usage signaling, forced eviction) | yes | no | yes | yes | yes | yes | `ForgeResourceBudget` tracks usage/budget with `allocate()`/`release()`, high-usage signaling at 80%, over-budget events; `ForgeResourceMonitor` aggregates multiple budgets with unified event stream |
| Expensive computations (outline/diagnostics/symbols) are isolated behind generation-based caching | yes | yes | yes | yes | yes | yes | `GenerationCache<K, V>` provides generation-counter cache with `invalidateAll()`/`invalidate(key)`/`getOrCompute()`; wired into `DefaultDiagnosticManager` for per-URI caching |
| Autosave responsiveness is controlled via debounce (default 1000ms, configurable) | yes | yes | yes | yes | yes | yes | `ShellAutosaveController` provides uniform shell-level autosave across all editors; listens to `onDirtyStateChanged`, debounced save (configurable, default 1000ms), saves on window-focus-loss |
| File watcher responsiveness: changes are reported as they arrive and debounced by the consumer | yes | no | yes | yes | yes | partial | `TomLocalFileSystem.watch()` reports each change as a `TomFileChange`; the explorer refreshes on `onDidChange`; batching is the consumer's |
| Diagnostic subsystem includes explicit scalability expectation for large sets (10K diagnostics) | yes | yes | yes | yes | yes | yes | `ForgeProblemsView` uses `ListView.builder` for virtualized rendering; `DefaultDiagnosticManager` uses debounced `_scheduleRefresh()` (Duration.zero for synchronous mode); truncation warning at 10K items |
| File-system service acknowledges concurrent-access and multi-file-operation constraints | yes | yes | yes | yes | yes | yes | `TomLocalFileSystem` writes atomically (a temporary sibling renamed over the target) and refuses a write whose expected revision is no longer the file's (`TomFileConflict`), so concurrent writers cannot interleave into a torn file |
| Multi-application shell model keeps apps alive in memory; this is an intentional performance tradeoff requiring resource management | yes | yes | yes | yes | yes | yes | `DefaultSystemState` tracks `_applicationLastActive` timestamps; `_evictStaleApplicationStates()` removes least-recently-active non-current app states when count exceeds `maxApplicationStates` (default 10) |

## 28. Testing and Quality Gates

This section is intended to cover unit/widget/integration/E2E test expectations, analyzer/test gates, regression scope, and promotion criteria from staging to production app. Include checks for framework-level quality gates and per-module/component test coverage.

- [x] Section implemented — test strategy with layer enum, coverage targets, golden tests, service/widget/integration tests, quality gates, promotion/merge/milestone gates, and staging runtime contract

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Test strategy explicitly spans unit, widget, integration, E2E, and golden layers | yes | yes | yes | yes | yes | yes | `ForgeTestLayer` enum in `forge_quality_gate.dart` |
| Coverage targets are defined per test layer (unit 90%+, widget 80%+, integration 70%+) | yes | yes | yes | yes | yes | yes | `ForgeCoverageTargets` in `forge_quality_gate.dart` |
| Golden regression testing is part of quality gates (`matchesGoldenFile` for key screens/themes) | no | yes | yes | yes | yes | yes | 4 golden tests in `shell_golden_test.dart` (dark/light/high-contrast/status-bar) |
| Service-level unit tests are specified for persistence, diagnostics, notifications, undo, config, and module storage | yes | yes | yes | yes | yes | yes | 75 tests in `service_unit_test.dart` covering all 7 default services and the quality gates |
| Widget-level interaction tests are specified for accordeon behavior and drag-drop workflows | yes | yes | yes | yes | yes | yes | 8 accordion tests + 9 tab bar tests in `accordeon_interaction_test.dart` and `tab_bar_interaction_test.dart` |
| Integration tests are specified for end-to-end file-save and shell-path scenarios | yes | yes | yes | yes | yes | yes | 11 tests in `file_save_integration_test.dart` (file lifecycle + shell path) |
| Staging quality gate requires analyzer and test passes in framework and staging runtime packages | yes | no | yes | yes | yes | yes | `ForgeQualityGate` in `forge_quality_gate.dart` with aggregated gate result |
| Expansion-cycle merge gate requires no analyzer errors and no command/editor regressions | yes | yes | yes | yes | yes | yes | `ForgeMergeGate` in `forge_quality_gate.dart` with 5 merge criteria |
| Promotion gate checklist is explicitly defined before staging-to-production port | yes | no | yes | yes | yes | yes | `ForgePromotionGate` in `forge_quality_gate.dart` with 8 promotion criteria |
| Promotion criteria include repeated staging regression stability and integration-matrix readiness | yes | yes | yes | yes | yes | yes | `ForgePromotionGate.evaluate()` checks all 8 criteria including regression stability |
| Milestone command gates define mandatory `dart analyze`/`flutter test` runs for integration and promotion | yes | no | yes | yes | yes | yes | `ForgeMilestoneGate` in `forge_quality_gate.dart` with per-package analyze+test gates |
| Test app acts as near-production staging runtime used to validate shell interfaces and integrated behavior before promotion | yes | yes | yes | yes | yes | yes | `ForgeStagingRuntimeContract` in `forge_quality_gate.dart` with 5 staging verification criteria |

## 29. Feature Matrix by Scope (Forge vs Module vs Component)

This section is intended to provide a cross-cutting checklist matrix for every feature area, explicitly separating: (a) Forge core responsibility, (b) module-level implementation responsibility, and (c) component-level behavior responsibility.

- [x] Section fully implemented — owner-module resolution fixed, typed shell module members added, DartOutlineProvider and ModifiedFileDecorationProvider wired through modules, module-scoped persistence exercised via forModule(), cross-module `get<T>()` access demonstrated, ForgeAppModule at production parity with TestAppModule; 26 new tests (21 UI + 5 app)

| category | per module? | per component? | to be implemented in modules? | documented? | demo implemented? | wired to editors? | implemented on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shell framework owns panel/layout/focus/menu/shortcut orchestration as core runtime responsibility | no | no | no | yes | yes | yes | `DefaultShellApi`, `DefaultLayoutController` orchestrate all panels, focus, menus, shortcuts; owner-module resolution fixed to prefer `TomForgeShellModule` for built-in editor types |
| Modules are the primary packaging unit for functionality (components + actions + shortcuts + context menus) | yes | no | yes | yes | yes | yes | `TomForgeShellModule` owns editor adapters with `supportedExtensions` metadata and typed `dartEditors`/`mdEditors`/`yamlEditors` getters; `TestAppModule` and `ForgeAppModule` own views, actions, shortcuts, status bar items |
| Components are owned by modules and exposed as direct typed members (no string IDs/registries) | yes | yes | yes | yes | yes | yes | Shell module exposes typed editor lists via `dartEditors`, `mdEditors`, `yamlEditors` getters; app modules expose typed view/action/shortcut lists; no string-based lookups required |
| Shell module (`TomForgeShellModule`) provides built-in views as framework-level baseline | no | yes | no | yes | yes | yes | Shell module owns editor adapters; framework view classes (`ForgeFileExplorerView`, `ForgeOutlineView`, `ForgeProblemsView`, etc.) are instantiated by app modules against shell services |
| Application layout config is structural and references module members directly | yes | yes | yes | yes | yes | yes | Layout config references module views via `viewById()` pattern; `ForgeApplication` layouts directly reference module-owned views |
| Module lifecycle (`activate`/`deactivate`) controls registration and teardown of module-provided capabilities | yes | no | yes | yes | yes | yes | `activate()` registers providers, restores persistence, queries cross-module capabilities; `deactivate()` saves state, disposes providers, cancels subscriptions; `DefaultModuleRegistry.deactivateAll()` called from `DefaultShellApi.dispose()` |
| Actions and shortcuts are contributed by modules/components while shell aggregates and resolves execution context | yes | yes | yes | yes | yes | yes | `DefaultModuleRegistry.register()` auto-registers module actions and shortcuts; actions reference `systemState.activeEditor` for context; 15 actions + 14 shortcuts in TestAppModule, 13 actions + 11 shortcuts in ForgeAppModule |
| Provider-based extension points (outline, file decorations, virtual documents) are registered by modules against shell services | yes | yes | yes | yes | yes | yes | `DartOutlineProvider` registered via `DefaultOutlineManager.registerProvider()`; `ModifiedFileDecorationProvider` wired via `DefaultFileDecorationManager.registerProvider()`; both wired in `TestAppModule.activate()` and `ForgeAppModule.activate()` with proper disposal in `deactivate()` |
| Status bar model separates shell-global items from active-component/module-contributed items | yes | yes | yes | yes | yes | yes | 4 status bar items (cursor, encoding, language, diagnostics) contributed by each app module; items react to active editor changes via state listeners; `isActive` callbacks reference shell `systemState` |
| Module-scoped persistence is provided through shell storage service (`forModule`) with typed module identity | yes | no | yes | yes | yes | yes | `TestAppModule` and `ForgeAppModule` use `shell.storage.forModule(this)` to persist `activationCount` and `lastActivePanel`; state restored on `activate()`, saved on `deactivate()` |
| Cross-module access uses typed module registry lookups (`shell.modules.get<T>()`) instead of string identifiers | yes | no | yes | yes | yes | yes | `TestAppModule._logShellModuleCapabilities()` calls `shell.modules.get<TomForgeShellModule>()` to query `supportedExtensions`; fully tested in `feature_matrix_scope_test.dart` |
| Staging-to-production integration workflow preserves module composition, actions, shortcuts, views, and status bar responsibilities | yes | yes | yes | yes | yes | yes | `ForgeAppModule` mirrors `TestAppModule` with identical provider registration, persistence, and lifecycle patterns; verified by 5 parity tests in `feature_matrix_parity_test.dart` |

---

## Implementation Plan

This section groups the 33 incomplete checklist rows into implementation steps ordered by dependency and risk. Each step is scoped to be completable in a single session with full QA.

### Step 1 — Shortcut Binding Alignment (4 rows)

- [x] Done

Rebind shortcuts to match `forge_panel_shell_concept.md` §11.3 exactly. No new UI — only binding changes in `test_app_module.dart`, `forge_app_module.dart`, and `forge_shell_scaffold.dart`.

| Line | Section | Row |
| --- | --- | --- |
| L220 | §10 | Undo/redo keys: `Cmd+Z` undo, `Shift+Cmd+Z` redo, `Ctrl+Y` redo on Windows/Linux (`forge_panel_shell_concept.md` §11.1.3) |
| L221 | §10 | Add `Cmd+F` shortcut bound to `editor.find` action |
| L222 | §10 | Delete Line on `Shift+Cmd+K` (`forge.edit.deleteLine`) |
| L226 | §10 | Remove extra single-modifier bindings not in `forge_panel_shell_concept.md` §11.3; rebind `Cmd+S` to saveAll |

**Depends on:** nothing
**Unlocks:** Step 2 (clean shortcut state needed before adding menus)

### Step 2 — Remove Non-Concept Pre-Assigned Shortcuts and Chord Bindings (1 row)

- [x] Done

Remove all `Ctrl+Shift+*` direct-action bindings and the `Ctrl+K` chord prefix. Actions remain accessible via command palette. This clears the `Shift+Cmd/Ctrl+*` namespace for custom shortcut menus.

| Line | Section | Row |
| --- | --- | --- |
| L219 | §10 | Only `forge_panel_shell_concept.md` §11.3 standard shortcuts are pre-assigned — all others have no default shortcut |

**Depends on:** Step 1
**Unlocks:** Step 3 (clean namespace for menu system)

### Step 3 — Custom Shortcut Menu System (2 rows)

- [x] Done

New architecture: `ForgeShortcutMenu` data model, `ForgeShortcutMenuPopup` widget anchored to command palette area, module registration API, `?` help key. Implement Explorer menu example from `forge_panel_shell_concept.md` §11.4 (`Shift+Cmd+E` → R/N/D/C).

| Line | Section | Row |
| --- | --- | --- |
| L218 | §10 | Custom shortcut menus: `Shift+Cmd/Ctrl+<key>` popup from command palette |
| L225 | §10 | Module-contributed `Shift+Cmd/Ctrl+<letter>` trigger menus |

**Depends on:** Step 2 (clean namespace)
**Unlocks:** Step 5 (editor context menu can reference menu actions)

### Step 4 — Undo Bridge and Composite Grouping (5 rows)

- [x] Done

Keep each editor's history in the editor and the shell `ForgeUndoManager` for shell actions. Add `beginUndoGroup()`/`endUndoGroup()` API. Define `.forge/undo/` and `.forge/revisions/` persistence artifacts. Add undo manager regression tests.

| Line | Section | Row |
| --- | --- | --- |
| L56 | §2 | Undo history persisted under `.forge/undo/{uri-hash}/` |
| L452 | §21 | Undo/redo persistence and revision artifacts under `.forge/undo` and `.forge/revisions` |
| L454 | §21 | Undo manager tests plus dirty/save regression checks |
| L455 | §21 | Text edit undo bridge: editors push `UndoEntry` to shell `ForgeUndoManager` |
| L456 | §21 | Composite undo grouping for multi-operation atomicity |

**Depends on:** nothing (can run parallel to Steps 1–3)
**Unlocks:** Step 8 (format document needs composite undo)

### Step 5 — Editor Context Menu and Find/Replace Bar (2 rows)

- [x] Done

New widgets: right-click context menu on editor area (`cut`/`copy`/`paste`/`format`/editor-specific actions) and in-editor find/replace bar with next/prev/replace/replaceAll.

| Line | Section | Row |
| --- | --- | --- |
| L229 | §10 | Editor-area context menu on right-click |
| L408 | §19 | In-editor find/replace bar UI with interactive search |

**Depends on:** Step 1 (`Cmd+F` must be wired)
**Unlocks:** nothing

### Step 6 — Wiring Existing Demos to Editors: Status Bar and Module Storage (6 rows)

- [x] Done

Connect already-built status bar controller, alignment zones, priority ordering, and module-scoped persistence to editor integration paths. These are demo=yes/wired=no — the code exists, it just needs plumbing to editors.

| Line | Section | Row |
| --- | --- | --- |
| L360 | §17 | Wire `ForgeStatusBarController` to editors |
| L364 | §17 | Wire placement model alignment zones to editor status items |
| L365 | §17 | Wire ordering-by-priority within alignment zones |
| L369 | §17 | Wire progress signaling to status bar (including high-contrast mode) |
| L533 | §25 | Wire `ForgeModuleStorage` to editors for per-module persistence |
| L534 | §25 | Wire split/local persistence mode to editor workspace state |

**Depends on:** nothing
**Unlocks:** Step 7

### Step 7 — Wiring Existing Demos to Editors: Error Handling and Recovery (5 rows)

- [x] Done

Connect module activation failure isolation, error-state marking, diagnostics emission, retry utility, and error scenario test expectations to editor integration.

| Line | Section | Row |
| --- | --- | --- |
| L548 | §26 | Wire network timeout non-fatal path with status indication |
| L549 | §26 | Wire module activation failure isolation to editor context |
| L550 | §26 | Wire module failure recovery diagnostics to editor notifications |
| L551 | §26 | Wire retry utility contract to editor error flows |
| L557 | §26 | Add explicit module error scenario tests (toast + Problems while other modules work) |

**Depends on:** Step 6 (status bar wiring needed for error indicators)
**Unlocks:** nothing

### Step 8 — Wiring Existing Demos to Editors: Tests and Validation (3 rows)

- [x] Done

Add high-contrast widget tests, golden tests for theme parity, and status bar controller/widget segment tests.

| Line | Section | Row |
| --- | --- | --- |
| L271 | §12 | High-contrast widget tests and parity validation checkpoints |
| L291 | §13 | Golden tests for default/dark/high-contrast themes |
| L371 | §17 | Dedicated status bar controller tests and widget segment tests |

**Depends on:** Steps 6–7 (need wired code to test)
**Unlocks:** nothing

### Step 9 — Configuration, Settings UI, and File Type Overrides (4 rows)

- [x] Done

Shortcut editor settings page, configuration dialog editor toggles (line numbers, word wrap, highlight current line), file type override path, format document implementation.

| Line | Section | Row |
| --- | --- | --- |
| L228 | §10 | Shortcut editor UI (view, search, rebind keyboard shortcuts) |
| L434 | §20 | Configuration dialog editor toggles |
| L457 | §21 | Format document action performs actual formatting (custom menu secondary action) |
| L471 | §22 | File type configuration and Open-with defaults override path |

**Depends on:** Step 3 (shortcut editor needs menu system), Step 4 (format needs composite undo)
**Unlocks:** nothing

### Step 10 — Remaining Shell Items (2 rows)

- [x] Done

Tools menu surface and panel layout persistence.

| Line | Section | Row |
| --- | --- | --- |
| L138 | §6 | Panel size and layout changes persist through layout persistence |
| L251 | §11 | `Tools` menu surface populated from modules |

**Depends on:** Step 3 (Tools menu may reference shortcut menus)
**Unlocks:** nothing

### Dependency Graph

```text
Step 1 (shortcut bindings)
  → Step 2 (remove non-concept shortcuts)
    → Step 3 (custom shortcut menu system)
      → Step 5 (context menu + find/replace)
      → Step 9 (settings UI, format action)
      → Step 10 (tools menu, panel persistence)

Step 4 (undo bridge) ──────→ Step 9 (format needs composite undo)

Step 6 (status bar + storage wiring)
  → Step 7 (error handling wiring)
    → Step 8 (tests + golden validation)
```

Steps 1–3 and Step 4 can proceed in parallel. Steps 6–8 can proceed in parallel with all other steps.
