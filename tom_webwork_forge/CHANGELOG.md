# Changelog

## 0.1.0

- Single-section documents and the content editors (webwork 07_woneb12): `WebworkForgeModule.contentTypeEditorChoices` (rich text, spreadsheet, board and contacts by body type, graded `editors.webwork<Kind>Editor`), `openSingleSection` (a single-section document opens in its section's editor), `singleSectionKinds`, `singleSectionChoiceId`, and `exportMarkdownAction` (the rich-text section in front as Markdown, `webwork.exportMarkdown`). `tom_webwork_documents` is a dependency.
- The script editor comes from `tom_webwork_script_editor` (webwork 10_woneb1), no longer from `tom_webwork_views`.
- `WebworkForgeModule.officePasswords` (webwork 07_woneb22): the office editor's password host over the module's session, which Webforge hands to Forge's office module.
- Forge's office and PDF editors opened from the Webwork application show inside it (webwork 07_woneb21): the module places Forge's editor in a Webwork Documents pane instead of bringing Forge's application to the front, closes Forge's editor when its pane closes, and takes it out of the pane when Forge closes it.
- A document's office and PDF file sections open in Forge's editors (webwork 07_woneb15; one office editor type in Webforge): the module contributes the session's file systems to Forge (`ForgeFileSystemsExtra` of `WebworkAppState.editableFileSystems`) and the session asks Forge's shell for a file section's editors (`WebworkAppState.fileEditorsKit`); Forge's application comes to the front before such an editor opens (`fileEditorOpening`), since Forge keeps open editors per application. A save writes the section, the document's Save takes it to its tier.
- The reminder clock starts with the module's settings (webwork 07_woneb6): `webworkForgeAdoptSettings` calls `WebworkAppState.startReminderClock`, so Webforge's items ring as the standalone app's do.
- A section's own Forge tab (`ForgeWebworkSectionEditor`) is drawn by the standalone shell's tab editor (webwork 06_woneb18, D37 §2.3): a `WebworkTabEditor` over its own `WebworkTab` (`tabEditor`, `tab`), hosted with the session's tabs; its view state adds the scroll, and a Save as carries the whole place to the copy.
- The Webwork full-screen application on the area layout as D37 amended says (webwork 06_woneb11): it draws its own action bar under Forge's title bar (`drawsOwnActionBar`), its status fields are its one item in Forge's status bar (`webworkApplicationStatusFields`) while the hosted shell draws no status line, the frame's commands are its contributions to Forge's command search and menu (`webworkApplicationActions`), and the notifications that need the user are mirrored to Forge's with *Show* (`WebworkForgeNotificationMirror`); `WebworkInItsTheme`. Texts: `application.showNotificationText`.
- The configuration page draws `WebworkConfigurationPanel(withAccount: true)`, and the hosted Webwork keeps the `notifications` group through `persistNotificationSettings` (webwork 06_woneb10, D4 §5).
- The hosted Webwork's diagnostics go through `WebworkSessionLog` into Forge's view and the Output tab's ring (webwork 06_woneb8, D4 §2.11).
- `WebworkForgeProblems`: the hosted Webwork's Problems in Forge's Problems view, as analysis diagnostics under each document's URI (webwork 06_woneb7, D4 §2.11).
- `WebworkForgeModule.systemNotifier`: the platform's notifications the hosted Webwork rings its reminders and appointments through (webwork 06_woneb6, D4 §2.10).
- The Webwork application adopts the `notifications` settings group and keeps the notification history beside its settings (webwork 06_woneb5, D4 §2.10).
- Unsaved work is kept on the device (webwork 06_woneb3, D4 §4.3): `WebworkForgeHosting.localCopiesMedium`, `local-copies/` beside the device file; the Webwork application writes the copies of unsaved documents before it answers Forge's quit, and no longer objects to quitting over them.
- The action titles are `tom_webwork_ui`'s (`webworkActionTitle`, `webworkActionTextScope`; webwork 06_woneb14): `webworkForgeActionTitle` and the `actions.*` entries of this package's resource files are gone, the actions graded as `tom_webwork_ui.actions.<x>Action`.

- The document editor draws its document with `WebworkDocumentView`, the tab bodies the standalone shell draws, over the session's tabs (`WebworkAppState.tabs`; webwork 06_woneb13).

- `ForgeWebworkEditor.documentEditorId`, `WebworkForgeModule.viewIds` and `WebworkForgeModule.settingsPanelId` are `@visibleForTesting`: the authorization coverage test's seams (webwork unrefexports1).
- Takes `tom_todo_model ^8.0.0`, so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- Texts and authorization (webwork 05d_woneb7): `lib/resources/tom_webwork_forge_en.json` and `_auth.json`. Every `webwork.*` action Forge shows (the shared table, the host actions, the formatting group) has its title as `ForgeText.id` (`webworkForgeActionTitle`), graded as `actions.<x>Action` (tags `edit`, `export`, `destructive`). The views are graded as `views.<id>View`, the document and section editors as `editors.webworkEditor` / `editors.webworkSectionEditor` (admitted read-only or refused), the settings panel as `configuration.webworkPanel`. The status items, the file pickers' titles and the messages are texts. Both coverage tests.
- `ForgeWebworkEditor` honours Forge's `authorizationReadOnly` (webwork 05d_woneb6): it hands the grade to `WebworkAppState.setReadOnly`, reports `capabilities.isReadOnly`, names the changing `webwork.*` actions in `ownEditingActionIds`, refuses undo, redo, save, cut and paste, and its context-menu entries give `forgeNotPermittedTooltip()` as the reason. Copy, select all and search keep working.
- `WebworkForgeModule.fileDrop` (and `WebworkForgeHosting.fileDrop`): the host's drop target for files dragged in from the operating system, set on the session's state (webwork 05a_woneb16). The package itself takes no plugin.
- The shell actions implement `WebworkAttachmentActions` (webwork 05a_woneb14).
- The tests install the texts of `tom_rich_text_editor` and `tom_webwork_documents` beside the other modules'; the formatting actions send the module's command set.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
