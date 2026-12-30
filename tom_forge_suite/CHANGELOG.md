# Changelog

## 0.1.0

- Single-section Webwork documents: `ForgeSuiteModule.sectionDocuments` (`suite.sectionDocumentsModule`, `ForgeSectionDocumentsModule` with the sheet, contacts and board kinds), registered after the PDF editors and before the extensions' modules, so a `.webwork`, `.webwork.zip` or `.webwork.kdbx` of one section opens in its kind's editor and one of several sections is handed on to an extension's module; `composeForgeSuite(sectionDocumentKey:)` answers a KDBX document's key instead of the dialog; the file editors leave Webwork documents alone. Tests SSD-1..3 (tom_forge forgeadapt2).
- The sheet (`.csv`) and contacts (`.vcf`) editor types in the shells `ForgeSuiteLauncher` makes; the file editors leave a file they would only open as plain text to an editor type of the shell that takes its extension, so `.csv` opens in the sheet editor and `.vcf` in the contacts editor (tom_forge forgeadapt1).
- The passwords of protected office files (webwork 07_woneb22): `ForgeSuite.officePasswords` (`ForgeOfficePasswordHosts`), handed to the suite's LibreOfficeKit module; `ForgeSuiteExtension.officePasswords` adds an extension's hosts once its modules are registered; `composeForgeSuite(officePasswords:)` names the hosts, so a module given through `officeLokModule` takes the same. The library re-exports `ForgeOfficePasswordHosts`, `TomOfficePasswords`, `TomOfficePasswordKeeper` and `TomOfficePasswordPlace`.
- The Tom Secrets Manager's office password host is asked last: `composeForgeSuite` adds `TomSecretsOfficePasswords` (`tom_office_secrets`, by path) after the extensions' hosts, made by `forgeOfficeSecretsPasswords` with the shell's file system for a file's bytes and `ForgeOfficeSecretsNeverStore` (the shell's state store, `forge.officeSecrets.never`) for its never list; `officeSecretsPasswords: false` leaves it out. Tests SOP-3, SOS-1, SOS-2 (tom_forge forgeofficepw2).
- `test/office_passwords_test.dart` (SOP-1, SOP-2): an extension's keeper reaches the office module the suite builds itself, after the composition's hosts, and answers the prompt's place, its password and what is typed there (tom_forge forgeofficepw1).
- Tom Forge's suite library in a package of its own, moved from the Tom Forge
  application (`tom_forge/tom_forge_app`): `forge_suite.dart` with
  `composeForgeSuite`, `ForgeSuiteLauncher`, `ForgeSuiteExtension`,
  `ForgeSuiteModule`, the app module, the launch arguments and the public
  names it had. Webforge and Tom Forge's own application start from it, so no
  application depends on another.
- Its texts and authorization declarations are `tom_forge_suite_en.json` /
  `_auth.json`, read under the scope `tom_forge_suite` (`forgeAppScope`).
- It carries the Dart editor's summary pair, and `forgeSuiteDartSummaries`
  (now a constant) is the default of `composeForgeSuite` and
  `ForgeSuiteLauncher`.
