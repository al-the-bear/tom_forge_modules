# Changelog

## Unreleased

- `ForgeRightPanel` draws a tab's `view` when it has one (`ForgeRightPanel.viewKey`) (webwork 06_woneb5).
- `ForgeRightPanel.trailing`: widgets at the end of the tab strip (a host's panel buttons); none by default (webwork 06_woneb2).

- The status bar's height is a floor (`ForgeDimensions.statusBarHeight`) that grows with the text scale; `ForgeStatusItem.flex` makes an item share the bar's width and ellipsize; the text and icons take `ForgeShellTheme.statusBarForeground` (new, optional; null keeps `onPrimary`). A bar without flexible items, with Forge's theme, looks as before (webwork 06_woneb15).

- `ForgeActionItem.selected` makes an item a toggle, drawn pressed (and announced toggled) while it is on; `ForgeActionBar.scrolls` makes a row too narrow for its buttons scroll sideways instead of moving them into the overflow menu. `ForgeActionBarButton` is the bar's button, public so a host's tests can read its state. Forge's own bars are unchanged (webwork 06_woneb14).

- `ForgeStatusBar` cuts items wider than the window at its right edge
  instead of overflowing (texts differ per host: a path, a label); when the
  items fit, left, centre and right sit as before.

## 0.2.0

- **Texts in the package's resource file** (webwork 05d_woneb4): the
  widgets' fixed wordings (the action bar's overflow, the command list and
  quick pick, the find bar, the error recovery and input dialogs, the
  notification popup, the status bar's progress line) are entries of
  `lib/resources/tom_forge_shared_ui_en.json`, read at the root under
  `tom_forge_shared_ui` (`ForgeSharedUiTexts.textScope`, `ForgeSharedUiText`
  for the Find action's title); the buttons, icon buttons and search fields
  are declared in `lib/resources/tom_forge_shared_ui_auth.json` and drawn by
  their grade (`ForgeGraded`). Through the kit's `ForgeTextScope.library`,
  not `tom_flutter_ui`, so the kit's consumers stay free of the crypto
  packages (tom_forge forgemods6, forgemods7).
  **Breaking:** `ForgeCommandList.placeholder` is nullable (the library's
  hint when null); the status bar tells a finished task by
  `ProgressEvent.isFinished`.
- Coverage tests and a `test/flutter_test_config.dart`.

- `ForgeRightPanel(model:)` draws the kit's `ForgeRightPanelModel`: the tab
  strip (global tabs with their badges, then the active area's tabs) above
  the front tab's subpanels as accordion sections, opened, closed and
  resized through the model.
- **UI authorization**: `ForgeGraded` draws an optional part of a host as
  its grade says: not built for none, greyed out and inert under the
  not-permitted tooltip for disabled and read, below a `ForgeAuthGrade`.
- **UI authorization**: `ForgeNotPermitted` puts the not-permitted tooltip
  around an element the user sees but may not use; the menu entries, the
  command list rows and the action bar buttons (`ForgeActionItem.notPermitted`)
  show it for an action of grade disabled or read.
- Context menu: submenus and checkmarks. `forgeContextMenuItems` draws a
  submenu entry (`ForgeContextMenuEntry.children`) with an arrow and a
  checkable one (`checked`) with a checkmark or its room
  (`forgeContextMenuCheckKey`); other entries are drawn as before.
  `showForgeContextMenuEntries` opens a chosen submenu beside its row (right
  of the menu, or left of it near the right edge);
  `runForgeContextMenuEntry` does the same for a surface that draws its own
  menu with `forgeContextMenuItems` among its items.
- `ForgeSessionFileFrame`: the state of a file an editor reads and saves
  through the kit's `ForgeSessionFile`, drawn above the editor (re-exported
  from `tom_file_session_ui`, one implementation with `tom_file_editors`).
- The package draws the models of `tom_forge_kit` and depends on it; it
  imposes no layout, and every element works without the panel shell.
- Action bar: `ForgeKitActionBar(api:, model:)` over a
  `ForgeActionBarModel`, following the kit's state and key bindings, and
  `ForgeActionBar.kitGroups`; `ForgeActionBar(groups:)` is unchanged.
- Status bar: `ForgeKitStatusBar` over `ForgeKitStatusItem`s (and
  `.forApi`), filtered by the kit state and rebuilt on its changes, with the
  progress inline.
- Context menu: `showForgeKitContextMenu` and `ForgeContextMenuPresenter`
  over the kit's `ForgeContextMenuController`.
- Dialogs: `ForgeDialogPresenter` and `ForgeDialogLayer` draw the kit's
  quick pick and input box (`api.dialogs`).
- Notifications: `ForgeNotificationLayer` (toasts and history together),
  `ForgeNotificationOverlay.forApi`, `ForgeNotificationPopup.forApi`,
  `forgeNotificationManagerOf`.
- Focus: `ForgeFocusIndicator.kit` follows the kit's focused component.
- New: menus (`ForgeMenuButton`, `forgeMenuChildren`, `forgeMenuEntryKey`
  over a `ForgeMenuModel`), the command list (`ForgeCommandList`,
  `forgeCommandListEntryKey`), and `ForgeEditorSurface`, which shows any
  `ForgeEditor` connected to the kit: its state, its keys, undo, redo, the
  clipboard and find.
- `ForgeContextMenuEntry`, `ForgeQuickPickItem` and `StatusBarAlignment` live
  in `tom_forge_core` now and are re-exported from where they were, so this
  package's users are unchanged.

## 0.1.0

- `ForgeActionBar` over `ForgeActionGroup` / `ForgeActionItem`: groups,
  enablement per item, overflow menu. Forge's title-bar action bar uses it.
- `ForgeStatusBar` over `ForgeStatusItem` (visibility listenable, colour,
  emphasis, widget slot), with a rebuild listenable and a progress message.
  `StatusBarAlignment` moved here. Forge's status bar renders through it.
- `ForgeFixedListenable`.
- `ForgeInputBoxOverlay`, `ForgeQuickPickOverlay` with `ForgeQuickPickItem`,
  `ForgeErrorRecoveryDialog` with `ErrorRecoveryAction`, and
  `ForgeFocusIndicator`, taken out of `tom_forge_shell`, which re-exports
  them.
- `ForgeNotificationOverlay` and `ForgeNotificationPopup`, taken out of
  `tom_forge_shell`; the package now depends on `tom_forge_core` and
  re-exports its `DefaultNotificationManager`, `NotificationItem` and
  `NotificationSeverity`. Choosing a toast's action now also removes the
  toast (it used to stay on screen after answering).
- Context menus: `ForgeContextMenuEntry`, `forgeContextMenuItems` and
  `forgeContextMenuEntryKey`, taken out of `tom_forge_shell`, and the new
  `showForgeContextMenuEntries`. The shell keeps `ForgeContextMenuController`
  and `showForgeContextMenu`, which draws through it.

- `ForgeShellTheme` (dark, light, high contrast), `ForgeDimensions` and
  `ForgeAnimations`, taken out of `tom_forge_shell`, which re-exports them.
- `ForgeShellTheme.forMode` follows the platform's brightness for
  `ThemeMode.system`; high contrast is its own flag.
- `forgeThemeData`: the Material theme of a Forge application with the shell
  theme installed.
