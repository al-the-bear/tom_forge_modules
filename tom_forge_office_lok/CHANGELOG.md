# Changelog

## Unreleased

- `ForgeOfficePasswordHosts` (webwork 07_woneb22): several password hosts as the module's one `passwords` — asked in order, the first that has a password gives it and hears whether it fitted, the first keeper naming a place keeps the file; hosts may be added after the module was made.
- The library exports the password types its module's `passwords` takes (`TomOfficePasswords`, `TomOfficePasswordKeeper`, `TomOfficePasswordPlace`), so a host names them without depending on `tom_office_editor`; a keeper makes the password prompt offer *Remember in this document* (webwork 07_woneb17).
- The storage hook is asked for the file system `forgeFileSystemFor` names — the application's, else one a module contributes (`ForgeFileSystemsExtra`) — so a Webwork document's file section opens in the LibreOfficeKit editor in Webforge (webwork 07_woneb15).
- `ForgeOfficeLokModule.storageOf`: the storage hook of a file of the
  application's file system (default `tomDocumentStorageOf`), as the PDF
  modules have it, so an application whose file system joins several gives
  the one the file is in (webwork 07_woneb11). `ForgeOfficeLokWorkspace`
  passes it through.
- The install help and the detection view grade themselves: the module
  passes `onInstall` and `onChooseLibreOffice` unconditionally, and the help's
  install buttons are graded by `tom_tool_installer_ui`'s own
  `installHelp.installButton` (the `installHelp` entry left
  `tom_forge_office_lok_auth.json`). `LibreOfficeTool.installationOf` keeps
  the installation behind each copy, so the help shows its reason code and
  parameters.
- The module passes Forge's file system through as the editor's storage
  hook: a file of a file system without local paths opens on a working copy
  (the module's `deviceFiles`, default `TomOfficeDeviceFolder.temporary()`)
  and is saved back through the file system; `passwords` reaches the editor.
  `ForgeOfficeEditor` takes `storage` (`tom_file_session`'s
  `TomDocumentStorage`), `deviceFiles` and `passwords`. A file has a local
  path when the application's file system is a local one
  (`tomDocumentStorageOf`), not by its URI's scheme.
- The LibreOffice installer moved to `tom_tool_installer`
  (`TomRouteInstaller`) and the install help to `tom_tool_installer_ui`;
  `forgeLibreOfficeInstaller` builds the installer with this package's trail and
  texts, and every install asks for confirmation after showing the publisher,
  the terms and what goes where.
- The title extension's `read-only` is read from the package's texts
  (`title.readOnlyText.label`) instead of a literal in the code.
- The editor honours `authorizationReadOnly`: while the user's authorization
  grades it `read` the document is held read-only through the controller's
  `setReadOnly` (loaded read-only in LibreOffice), keyboard input, undo,
  redo, cut, paste and save are refused, the title extension reads
  `read-only` and `capabilities.isReadOnly` is true; when the grade ends the
  document is loaded for editing again (`test/read_only_test.dart`). A
  document with unsaved changes when the grade starts stays loaded, held by
  the controller's guards: LibreOffice's dialogs are closed, drags that could
  move content are dropped, find opens the editor's find bar, and
  LibreOffice's view is set read-only (`viewReadOnly`) until the grade ends
  (FOFF-RO-2). A click on a form field or a content control's check box can
  still toggle it in memory, an accepted gap (clicking keeps working fully).
- The helper is named as looked for: the application's bundle, then
  `$TOM_BINARY_PATH` (`findHelper`), in the module's documentation and in the
  error when neither has it.
- The install runner, checked on bigbeast and legiondary01: executables are
  found through `installExecutableExists` (winget's alias), PATH folders lose
  a trailing backslash, each command's input is closed so a prompt ends
  instead of hanging, and the elevated Chocolatey log is decoded by its
  byte-order mark (`forgeDecodeInstallLog`, UTF-16 from Windows PowerShell);
  a log read error no longer replaces the exit code.
- LibreOffice's install help (`TomLibreOfficeInstallHelp`, DPLD-3) in the
  missing-LibreOffice panel (missing, too old, unusable; *Choose
  LibreOffice…* and the alternative route kept) and in the External Tools row
  (`ForgeLibreOfficeTool.buildHelp`, `helpBuilder`, `lastInstallation`).
- `ForgeLibreOfficeInstaller` runs a confirmed route: Homebrew and winget as
  the user, Chocolatey in an elevated PowerShell, apt/dpkg/rpm through
  `pkexec`, TDF's Linux archive downloaded, checked against its published
  SHA-256, unpacked and installed; `PATH` with Homebrew's folders on macOS
  (`forgeInstallSearchPath`); output streamed, *Stop* kills; detection runs
  again when it ends. Injectable process starter
  (`ForgeInstallProcessStarter`) and HTTP (`ForgeInstallHttp`).
- `ForgeOfficeLokModule`: `installer`, `install(route)`,
  `buildInstallHelp(installation)`; `ForgeOfficePanelActions.installHelp`.
- New dependency: `crypto` (the SHA-256 check).

## 0.1.0

- The LibreOfficeKit office adapter, moved out of `tom_forge_office_editors`
  (split by route, R6): `ForgeOfficeLokModule` (a kit module: `activate(ForgeKitApi)`,
  no shell), `ForgeOfficeEditor`, `ForgeOfficeHost` (over `ForgeKitApi`),
  `ForgeOfficeKind`, `ForgeLibreOfficeTool` (contributed as the kit's
  `ForgeExternalToolsExtra`), `kForgeOfficeDebug`.
- Another route joins as `ForgeOfficeAlternativeRoute` (the missing-LibreOffice
  panel's button, the file-type default, its open editors); what the kit has no
  port for is given: `preferences`, `openExternal`, `filePickers`, `windowFocus`.
