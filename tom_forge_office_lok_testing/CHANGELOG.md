# Changelog

## Unreleased

- `ForgeOfficeLokWorkspace` takes a file-system `root` (another scheme than
  `file:` makes files without a local path) and keeps the editors' copies in
  `deviceFiles` (`FakeOfficeDeviceFiles`); `ScriptedOfficeHelper` writes saves
  to a fake `device` and leaves the modified flag on a copy
  (`takeOwnership: false`).
- The install runner's fakes: `FakeInstallStarter`, `FakeInstallProcess`,
  `FakeInstallHttp`, `forgeOfficeTestInstaller`; `ForgeOfficeLokWorkspace`
  takes an `installer` (default: a fake one, never a real install).

## 0.1.0

- The LibreOfficeKit parts of `tom_forge_office_editors_testing`, and the
  adapter's test bed (`ForgeOfficeLokWorkspace`, the External Tools section).
