# Changelog

## 0.1.0

- Device-local autosave and the explicit Save (webwork 06_woneb3, D4 §4.3, §4.5, D28 §3): `WebworkLifecycleController` takes a `localCopiesMedium`, applies a document's local copy on open (`onLocalCopyConflicts`, `onLocalCopyUnreadable`) and drops it on save and Save as; `WebworkAutosave` (`WebworkAppState.autosave`) writes the copies about 2 s after a change and every `autosaveInterval` (`WebworkDeviceSettingsController.adoptAutosaveInterval`), flushed when the app is hidden and before it quits (`webworkKeepUnsavedOnDevice`); "unsaved — kept on this device" / "not kept" on the tab and in the status line (`WebworkAppState.unsavedNoteOf`, `WebworkTabs.unsavedNoteOf`); Save all lists the unsaved documents (`showWebworkSaveAllDialog`), quitting asks Save all and quit / Quit / Cancel (`showWebworkQuitUnsavedDialog`); `webworkWorkAtRisk` no longer counts unsaved documents the device keeps. The explicit save carries the pull's merge losers (`WebworkSyncController.pendingHistoryFor`, `historyDelivered`). Texts and grades: `unsaved.*`.
- The frame's maximize and focus actions (webwork 06_woneb2, D4 §2.6, §2.8, D12 §3.3): `webworkFrameActions` gains `webwork.maximizeMiddle` (Primary+Shift+M), `webwork.maximizeAll` (Primary+Alt+Shift+M), `webwork.focusNextRegion` (F6) and `webwork.focusPreviousRegion` (Shift+F6), the layout's actions titled and graded in its scope; the desktop shell maximizes, collapses its side panels in a narrow window and moves the focus region to region through `tom_area_layout`.

- The status line is the shared status bar (webwork 06_woneb15, D4 §2.3): `webworkStatusItems` gives the fields and indicators as `ForgeStatusItem`s for the area layout's `statusItems`, the text fields flexible; `webworkStatusBarTheme` / `webworkFrameTheme` draw it on Webwork's surface colours. The fields' texts and grades are `status.*` in the resource files; "A password section has no source view" moved to `common.noSourceViewMessage`. Retired: `WebworkStatusLine`.

- Webwork's actions are kit actions and the icon bar is the shared action bar (webwork 06_woneb14, D4 §2.4, D12 §3.3): `registerWebworkKitActions` registers the standalone host actions, the shared vocabulary, the formatting commands and the frame's actions (`webworkKitActions`, `WebworkKitActionIds.syncNow`, `.showFormatting`) in the root's kit, titled in the declaring package's scope (`webworkActionTitle`, `webworkActionTextScope`, moved from `tom_webwork_forge`'s `webworkForgeActionTitle`; texts and grades `actions.*`, `icons.*`) with their keys bound through the kit's shortcut manager; undo and redo are the kit's standard editing actions, routed to the active tab's history (`WebworkTabHistory`, `WebworkTabEditor.history`, `WebworkTabs.historyOf`). The icon bar is the layout's `iconBarGroups` (`webworkIconBarGroups`, `webworkIconBarItem`) in D4 §2.4's groups and order, toggles drawn pressed; the phone row is `WebworkPhoneActionRow`. `WebworkShell` runs a key through the kit's bindings, and `showWebworkCommandSearch` (Primary+Shift+P, `webwork.commandSearch`) lists every action. `WebworkFrameAction` carries its `ForgeText` title, text scope and `ForgeShortcutKey`. The heading commands have one icon per level. Retired: `WebworkIconBar`, the `webwork.undo` / `webwork.redo` host-table entries, the shell's `CallbackShortcuts`. Test keys: `forge.actionBar.<id>`.

- The Documents area's tabs are kit editors in the area layout's panes (webwork 06_woneb13, D4 §2.2, §2.7): every tab kind (section and document root, file, view, Settings page) is a `WebworkTabEditor` with its URI (`webworkTabUri`, `webworkTabOf`) and its view mode as its saved state, opened, moved and closed through `WebworkAppState.tabs` (`WebworkTabs`) over the layout's editor host; a tab closed from its row asks through the shell's close question (`webworkMayCloseTab`); `WebworkDocumentView` is one document's tabs for Webforge. Documents registers `TomAreaPanes` (Explorer rows dropped on the panes open there, the trail docked below them, `WebworkTrailDock`, `WebworkWelcomePane`) and keeps the open documents as its area state; `restoreWebworkWorkspace` restores through the layout, a remembered tab whose document is not reopened being a `WebworkPlaceholderEditor` with Locate and Close, never a prompt; a device's old editing-area entries are read once (`webworkMigrateEditingArea`). `webworkKitApi` builds the kit API the roots draw the editors with (`WebworkAppState.kitApi`). Retired: `WebworkWorkspaceController`'s panes and tab API (`panes`, `activeTab`, `openSection`, `layout`, `restoreLayout`, ...), `WebworkPane`, `WebworkEditorPane`, `WebworkEmptyPaneTarget`, `WebworkTabDrag`, `WebworkDocumentsMiddle` and the old tab layout types; `WebworkWorkspaceController.openDocument` asks for its root to be shown (`reveal`, `takeRevealRequests`); `WebworkLayoutPersistence` keeps the phone overlay cluster only. Texts and grades: `tabs.*`. New dependency: `tom_forge_core`.

- The frame on the area layout (webwork 06_woneb1, D4 §2): `webworkAreaLayout` registers Webwork's areas into `tom_area_layout` — Documents (the Explorer, Categories, Search, the Workspace browser where a root registered one, and the interim Boards and Collaboration tabs; its middle panel the editing area, `WebworkDocumentsMiddle`) and the pinned Configuration and Account — held by `WebworkAppState.areaLayout`; `webworkFrameActions` are D12 §3.3's panel toggles, area actions and area switching, bound to their keys by `WebworkShell` and checked against their grades when they run. `WebworkActivityArea`, the side panel and its width (`setActivityArea`, `sidePanelWidth`, `webworkSidePanelWidth`) are gone; `WebworkWorkspaceLayout` no longer carries a side panel width. The areas' and actions' texts and declarations are `areas.*` and `actions.*` in the package's resource files. New dependencies: `tom_area_layout`, `tom_forge_kit`, `tom_forge_shared_ui`.
- The AI notice reaches the user in the reader's words (webwork agentsdkreasons2): `WebworkAiController.notices` takes values (`Stream<Object>`: an `LlmUnavailability`, an `AgentSdkMessage`, or a transport's own sentence), worded by `tom_tool_installer_ui` when `pendingNotice` is read; `describeFailure` words a failure's `AgentSdkMessage` cause, and an unreachable failure from the provider's `unavailability`. The install notice's words, the AI settings section's (the VS Code windows, the Node.js path) and the unexpected-install-failure sentence are `lib/resources/tom_webwork_ui_en.json` entries (`ai.install.*`, `ai.settings.*`), read in `lib/src/ai/ai_words.dart`, which the coverage test checks.
- The AI gate's reasons and the server install carry values up to the shell (webwork agentsdkreasons1): `WebworkAiServerInstall.run` reports `AgentSdkMessage` steps and resolves to an `AgentSdkMessage` failure (`tom_tool_installer` 0.3.0), worded by `tom_tool_installer_ui` when the install notice shows them; `unavailableReasonFor` (and so the status line) and a notice that arrives while the gate is shut word the provider's `unavailability` (`agentSdkUnavailabilityText`), else show the far end's own sentence; the settings panel's Node search account is `agentSdkNodeFindingsText` (its own English copy is gone). New dependencies: `tom_tool_installer`, `tom_tool_installer_ui`; the suite installs `tom_tool_installer_ui`'s texts.
- `webworkResolveText` is `tom_webwork_scripts`' `webworkInstalledText`, the one resolver a script's worker uses too (webwork scriptmarkers1).
- Takes `tom_todo_model ^8.0.0`, so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- "AI is not configured in this build" is the shell's own text (`ai.notConfiguredText`, `webworkAiNotConfiguredText`, webwork 05d_woneb22): the AI controller tells a build without AI by `LlmProvider.isConfigured`, not by comparing `tom_llm`'s sentence, which is gone. The status line stays silent for it; the disabled control's tooltip shows the text.
- `tom_llm` 0.2.0 says nothing to a user (webwork 05d_woneb17): a busy session and the session registry's refusals are shown in `tom_ai_trail_ui`'s words (`tomAiTrailSessionErrorText`, in `describeFailure`, the run dock and the agent run's session picker); the AI settings word the Node search's findings (`LlmNodeResolution.findings`), English like the rest of that panel until the shell's text migration. `webworkSetReaderTimeZone` awaits `tomSetupTimezones()` first (a browser fetches the database).
- The reader's time zone (webwork 05d_woneb16): the roots set it to the device's with Tom Core's `tomSetReaderTimeZone` (`tom_core_kernel_base` 1.5.0, `tomDeviceTimeZone`), so a time a text formats reads as Dart's local time and as the calendar reads its days; WONEB16-4/5 hold the sync line to it.
- The shell grades a section tab by its editor (webwork 05d_woneb15): each body type's section editor is declared (`editors.<type>Editor`, `webworkSectionEditorAuthId`, `webworkSectionEditorGrade`, `webworkSectionEditorTitle`). A tab whose editor is below `full` holds its document read-only (`WebworkAppState.tabGrade`, `syncTabGrade`; one hold per tab, checked again when the open set or the grades change, dropped when the tab closes); at `none` it shows `editors.notPermittedText` instead of the body (`WebworkGradedSectionEditor`).
- The `read` grade (webwork 05d_woneb6): `WebworkAppState.isReadOnly` / `setReadOnly` (one hold per host editor) and `WebworkSectionEditorHost.isReadOnly`. While a document is read-only the section's body is built `readOnly`, the source view applies nothing, a dropped file is not added, the frame's categories lose add and remove, the AI and script buttons and the Explorer's drag and bulk operations are refused, and every `WebworkAction` that changes the document (`changesDocument`, all but the fold) is unavailable with `webworkReadOnlyReason()`.
- Resolves the pure-Dart packages' references (webwork 05d_woneb3): `webworkResolveText`, `webworkResolveLabel`, `webworkNoticeText` and `webworkShownNotice` read the root's assembled texts. The storage failure dialog, the annotation notices, the Explorer's unresolved references, integrate on save, the print and copy flows (`text:` to the renderers), refusals and undo labels show the reader's words.

- A dropped file above 1 MiB goes to the asset store; one over the document's per-object ceiling is left out and named (`drop.tooLargeMessage`); `WebworkSectionEditorHost.objectCeilingFor` (webwork 05a_woneb17).
- The content-view registry is keyed by MIME type (webwork 05a_woneb14): `register(bodyType, …, {shortName, placesEmbeds})`, families, `shortNameOf`; a foreign section with no editor opens in `WebworkAttachmentView` (*Open externally*, *Save as* through `WebworkAttachmentActions`), replacing `WebworkUnsupportedTypeBody`; a dropped file becomes a section (`runWebworkAddFiles`, `WebworkFileDropRegion`, the `fileDrop` seam). Texts and grades in `lib/resources/`.
- The shell holds a `WebworkItemIndex` per open document (`itemIndexFor`, webwork 05a_woneb13); `tom_query` from pub.dev.
- Format 2.0 (webwork 05a_woneb1): the source view compares `body_type`
  (an edit no longer fails on the absent `type:` key); the Explorer tree and
  a container's body skip a list's inline items; a foreign section's notice
  scrolls; the status line names the kind (`richtext`, `list`, …).
- The annotation surfaces are `tom_annotations_ui`'s (webwork 04e_woneb10),
  re-exported here: `TomAnnotationController` (with `scopeFor`),
  `TomAnnotationPanel`, `TomBackendMigrationPanel`, `showTomBackendMigration`,
  `TomAnnotationEditorRegistry` with `TomAnnotationTodoContext` (which names
  the anchor and carries the section as its `subject`) and
  `TomAnnotationIndicator` replace `WebworkAnnotationController`,
  `WebworkBackendMigrationPanel`, `WebworkAnnotationEditorRegistry`,
  `WebworkAnnotationIndicator` and the `webwork*` prose functions.
  `WebworkSectionAnnotationPanel` is the module's panel over Webwork's
  anchors (`WebworkSectionAnchors`, `WebworkAnnotationPanelHost`);
  `showWebworkBackendMigration` opens the migration panel with the folder's
  open sections and the P8 key prompt; `WebworkSyncController` implements
  `TomAnnotationSyncLoop`. The texts are the module's ("places", "parts").
- The annotation surfaces run on `tom_annotations` (webwork 04e_woneb8): the
  controller, the panel, the migration panel and the indicator name the
  module's types (`TomAnnotationStore`, `TomAnnotationScope` with Webwork's
  names, `TomCollaborationForm.fileNameIn`); they move to
  `tom_annotations_ui` in 04e_woneb10.
- Opening and saving across storage tiers is `tom_storage_ui`'s (webwork
  04e_woneb7), re-exported here: `TomLocationSteps`, `TomLocalPickers`,
  `TomStorageTier`, `TomLocationPick` with `TomPickedLocation` and
  `TomPickElsewhere`, the GitHub and git dialogs and locations
  (`showTomGitHubLocatorDialog`, `tomGitHubFolderLocation`,
  `showTomGitLocatorDialog`, `tomGitPlaceLocation`, …), `tomStorageSlug`,
  the storage step's report and the save-as dialog and refusals replace
  `WebworkLocationSteps`, `WebworkLocalPickers`, `WebworkStorageTier`,
  `WebworkLocationPick`, `showWebworkLocationPicker`, the `webworkGit*` and
  `webworkGitHub*` dialogs and locations, `webworkDocumentSlug`,
  `showWebworkStorageFailure`, `webworkSaveAsRefusal` and
  `showWebworkSaveAsRefused`. Webwork gives the module its document forms
  as kinds of file (`webworkStorageKinds`, `webworkStorageKindOf`,
  `webworkFormatOfStorageKind`); `runWebworkStorageStep` and
  `runWebworkSaveAs` run the module's flows (`webworkStorageFlows`,
  `webworkSaveAsDetails`). A new document inside a picked git folder now
  lands in that folder rather than at the repository's root.
- D6 §4's formatting command set is `tom_rich_text_editor`'s (`TomRichTextCommand`, `TomRichTextCommandSink`, …, re-exported by `rich_text_commands.dart` beside `WebworkRichTextFocus`), and `WebworkFormattingGroup` draws the module's `TomRichTextToolbar` under the scope `tom_rich_text_editor`. `showWebworkLinkDialog` and `WebworkFormattingGroup.palette` are the module's `showTomRichTextLinkDialog` and `tomRichTextPalette`.
- `webworkAction` is a declared test seam (`@visibleForTesting`): the hosts read the table through `webworkActions` and `webworkActionsIn`, and the calendar draws its own add button since its view moved to `tom_calendar_ui`.
- `webworkInstallTextResources`: a root installs its assembled texts before
  the first widget (webwork 04e_woneb2).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
