# Changelog

## 0.1.0

- `WebworkFileActions` and `WebworkHostFiles` (webwork 10_woneb1, moved from the desktop root's `WebworkLocalFileActions`): the file actions over each host's file access; `WebworkNativeFilePickers` is the desktop's. `webworkDesktopStorageTiers(cacheQuotaBytes:)` and `WebworkDeviceCache(defaultQuotaBytes:)` with `webworkMobileCacheQuotaBytes` (256 MiB) for the mobile root.
- `WebworkOfficePasswordHost` (webwork 07_woneb22, moved from the desktop root): the office editor's password host over a session's `WebworkAppState.officePasswords`, for both desktop roots. `tom_office_editor` is a dependency.
- `webworkDesktopOpenUri`: a link opened with the platform's handler, the office and PDF editors' `openExternal` (webwork 07_woneb11).
- The device binding adopts and writes the device key `areaGathering`, what each item area gathers (webwork 07_woneb4, D4 §2.1).
- `WebworkAppSettings.areaDocuments` and `persistAreaDocuments`: the synced `areaDocuments` group, each shortcut area's document (webwork 07_woneb3, D4 §2.1).
- The device binding adopts and writes the device key `recentDocuments`, the documents the Documents area's empty state lists (webwork 07_woneb2, D4 §2.1).
- The device binding adopts the device key `outputBounds` (webwork 06_woneb8, D4 §2.11).
- `WebworkLocalSystemNotifier`: system notifications over `flutter_local_notifications` (BSD-3-Clause) on macOS, Windows, Linux, iOS, Android and the web, exported from both entry points (webwork 06_woneb6, D4 §2.10).
- `WebworkDesktopSettings.notifications`: the user settings' `notifications` group, written with `persistNotifications` (webwork 06_woneb5, D3 §1.2).
- The device binding brings back and writes the AI session the trail panel showed (`aiTrailPanel.session`); `portable.dart` exports `WebworkDeviceLayoutStore` for the browser root's device file (webwork 06_woneb4, D4 §4.3).
- The device binding adopts the device key `autosaveInterval` (webwork 06_woneb3, D4 §4.3).
- The device binding restores through `restoreWebworkWorkspace(store:)`, the open documents and the tabs kept by the area layout (webwork 06_woneb13); `WebworkDeviceLayoutStore` reads a mapping with the old editing-area entries into the layout's form and saves no write that changes nothing; `webworkEditingAreaEntries` is `tom_webwork_ui`'s.

- `WebworkDeviceLayoutStore`: the area layout's state store over the device settings (webwork 06_woneb1, D4 §2.7) — the layout's entries beside the editing area's in `workspaceLayout`, a layout stored before the area layout read as the Documents area, `areaBar` and `forge.rightPanel.layouts` as keys of their own; the device binding restores the area layout before the editing area. New dependency: `tom_forge_kit`.
- `webworkDesktopOpenExternally`: an attachment opened through a scratch copy and the platform's handler (webwork 05a_woneb14).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
