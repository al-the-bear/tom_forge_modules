# Changelog

## 0.1.0

- The kanban body codec, the `match:` grammar and the sort keys are `tom_board`'s (webwork 07_woneb25): `WebworkBoardCodec`, `webworkMatchGrammar`, `WebworkMatchKey`, `WebworkBoardSortKeys`, `webworkEncodeBoardAnchor` and `webworkBoardPinNamesItem` name `BoardCodec`, `boardMatchGrammar`, `BoardMatchKey`, `BoardSortKeys`, `boardEncodeAnchor` and `boardAnchorNamesItem`; the bytes are unchanged. Seam S6 states the grammar once in `tom_board` and refuses a `MatchGrammar` a Webwork library constructs; BOARD-HOME counts the body codec as `tom_board`'s.
- The document format is `tom_document_format`'s (webwork 07_woneb24): `WebworkSectionCodec` emits, decodes and canonicalizes bodies through `TomFragmentCodec`; `WebworkBodyTypes`, `webworkCanonicalSectionId`, `webworkIsUuid`, `webworkSectionFileName`, `webworkPartShortId`, the item field order, the dataset key orders, the script source normalization, the contacts body normalization and `webworkBlockScalarTabLine` are the package's; the bundle store reads and writes its manifest through `TomBundleManifest`; the KDBX store's keys, reserved entries and entry UUIDs are `TomKdbxDocumentLayout`'s. The bytes are unchanged. The REUSABLE seam lets a shared module take `tom_kdbx_store` (BSD-3 since kpass3) behind an entry point of its own and fails a default entry point that reaches it.
- `webworkSingleSectionOf`: the one section of a single-section document, the file of a content editor's kind (webwork 07_woneb12).
- Office file passwords remembered in a KDBX document (webwork 07_woneb17; format spec §6.8): `WebworkDocument.rememberOfficePassword` (one mutation with its inverse, `officePasswordsChanged` naming the file section), `officePasswords` (`WebworkOfficePasswords`, protected values by file section), the reserved entry `…-000000000033` with `open:<section>` and `modify:<section>` protected fields, merged per section (`webworkMergeOfficePasswords`), never in a bundle (the strip warns), and `webworkOfficeFileNeedsPassword` (an encrypted OOXML or OpenDocument file, read from its bytes).
- Office and PDF file sections an editor saves (webwork 07_woneb11, D1 §7.13, D2 §2.5): `webworkReplaceFileBytes` (the file stored as a new one is: an asset above the threshold, text as text, else base64; one undo step) over `WebworkDocument.updateFileContent`, the one write an opaque section takes — its fields stay as read, only its file body changes (D6 §1). The FORGE-REACH seam lets the desktop root take the office and PDF adapters and follows what ships (`shippedReach`: a dependency's dev dependencies are its own suites').
- Contacts writes and references (webwork 07_woneb10, D41 §5, §7): `webworkPutContact` and `webworkRemoveContact` (one undoable write each, records that do not read kept as written), `webworkContactsOf` exported, `WebworkContactsImport.plan` (for the review), `webworkContactRef` and `webworkResolveContactRef` (`[<contacts document>]#<UID>`, the document relative to the item's and left out within one).
- A smart list's evaluation in parts the areas share (webwork 07_woneb7, D1 §7.11): `webworkSmartListCondition` (its `match` lowered), `webworkSmartListFiltersAdmit` (its filters over an entry, its computed properties read from the index it is in) and `webworkSmartListSorted` (its `sort`); `webworkSmartListItems` is built from them.
- `WebworkItemIndex` drops a further store's read that finishes after `dispose` instead of emitting on its closed stream, and places it by the list as it is after the read (webwork 07_woneb4).
- The device index of the item areas (webwork 07_woneb4, D4 §2.1, DPAREAS-6): `WebworkDeviceItemRecords` (per document the headlines of the sections holding items and the items' base fields, never a password section's content; an encrypted document's entries kept in memory only), `WebworkDeviceIndexFile` (its file, `device-index.webwork.json`), `WebworkDeviceIndexItemStore` (read-only, origin `WebworkIndexSource.deviceIndex`; the item index refuses a write through it). The device key `areaGathering` (`WebworkGatheringMode`, `webworkItemAreaIds`, D3 §1.1).
- The roaming `areaDocuments` settings group (webwork 07_woneb3, D4 §2.1): each shortcut area's document by locator (`WebworkAreaDocuments`, `WebworkAreaDocumentKind` with its well-known name and section type, `WebworkSettingsGroups.areaDocuments`); `webworkPlanContactsImport` / `WebworkContactsImport`, a `.vcf` imported into a contacts section as one undoable step.
- `WebworkChild.slot`: a plain reference slot naming a section of the same document, the factory a consumer builds a slot with (seam S2; webwork 07_woneb2).
- The device key `recentDocuments` (webwork 07_woneb2, D4 §2.1): the documents opened most recently on this device, newest first, at most `recentDocumentsLimit` (10).
- Problems' Items source (webwork 07_woneb1, D4 §2.11): a finished item that still rings — a reminder not acknowledged, or a `remind` rule's next reminder — is a warning (`WebworkItemOperations.ringingWhenDone`), beside missing dependencies and dependency cycles.
- The `notifications` group's `appointmentAlerts` (webwork 06_woneb16, D4 §2.10): the alerts an appointment without its own rings at, up to five leads `<n>m`, `<n>h`, `<n>d` (default `10m`; empty rings none), `WebworkNotificationSettings.appointmentAlertLeads`. A calendar section's appointments carry their own `alerts` (D9 §2.2, `tom_calendar_model` 0.4.0); the published section schema states them.
- `WebworkSyncSettings.directions`: the documents that sync in one direction only, by locator, for the sync tile's map (webwork 06_woneb17).
- The device key `outputBounds` (webwork 06_woneb8, D4 §2.11): per Output channel `{lines, bytes}`, `WebworkDeviceKeys.outputBoundFor`, `WebworkOutputBound.standard` (5 000 lines or 1 MiB).
- Problems (webwork 06_woneb7, D4 §2.11): `WebworkProblems` with `WebworkProblem`, `WebworkProblemSource`, `WebworkProblemSeverity` and `WebworkProblemAnchor`, set per owner and source and replaced when a check runs again; `webworkDocumentProblems`, a document's own findings (unreadable parts, unresolved references and reference cycles, formula errors, missing item dependencies and dependency cycles); `WebworkItemOperations.missingDependencies`; `WebworkScriptProblem`.
- Notifications (webwork 06_woneb5, D4 §2.10, D3 §1.2): `WebworkNotification` (kind, severity, summary, anchors, raisedAt, dedupeKey, state, origin) with `WebworkNotificationKind`, `WebworkNotificationSeverity`, `WebworkNotificationState`, `WebworkNotificationOrigin` and `WebworkNotificationAnchor`; `WebworkNotificationCenter` keeps the session's entries (deduplicated by `dedupeKey`, a dismissed one hidden until its condition ends, Mark all read, Clear done) and a device-local history bounded by days and entries (`WebworkMediumNotificationHistory`; an entry anchored in an encrypted document is held in memory only). The roaming `notifications` settings group: `WebworkNotificationSettings` (per-source panel and system switches, snooze steps, the date-only time, quiet hours, the history bound), `WebworkSettingsGroups.notificationSettings`.
- `WebworkDeviceKeys.aiTrailSession`: the session the trail panel showed, kept in `aiTrailPanel` (webwork 06_woneb4, D4 §4.3).
- Device-local copies and the explicit save (webwork 06_woneb3, D4 §4.3, D3 §1.1, D28 §3): `WebworkLocalCopies` writes, reads, applies (three-way, with conflicts), drops and sets aside the copies of documents with unsaved changes, encrypted as each document is (`webworkLocalCopiesFolder`, `webworkLocalCopiesBrowserStore`); the device key `autosaveInterval` (`WebworkDeviceKeys.autosaveInterval`, default 5 s, floor 1 s). `WebworkDocumentSyncUnit` pushes only what the user saved: an edit no longer makes it dirty, `requestSave()` does, and `pendingHistory` / `historyDelivered()` hand a pull's merge losers to the next save. The operation `webwork.autosave.failed`.
- The device keys `areaBar` and `forge.rightPanel.layouts` (webwork 06_woneb1, D4 §2.7); the second is one of the `layoutKeys` a layout reset clears. `sidePanelWidth` is read once, into the Documents area's left panel width, and no longer written.
- Takes `tom_todo_model ^8.0.0` again: the transitional `'>=7.9.0 <9.0.0'` is gone now that `tom_d4rt_dcli` 2.11.0 takes 8 (webwork todomodel8).
- The Webwork reference types (`WebworkCoreText` and its siblings in export, structure, scripts, documents and spreadsheets) are `ForgeText.library` references (webwork 05d_woneb4): a Forge component's `ForgeTextScope` reads them at the root too, as `webworkResolveText` does.
- Texts as references (webwork 05d_woneb3): every sentence a user reads is an entry of `lib/resources/tom_webwork_core_en.json`, handed out as a `WebworkCoreText` (a `ForgeText` whose key carries the package) and resolved by whoever shows it. Notices are `WebworkDiagnosticNotice` (`userMessage`; the log form unchanged), user-facing exceptions implement `WebworkUserFacing` beside their English developer message, mutation and undo labels are `ForgeText`, and the projections, codecs and iCalendar import take `text:` for the words they write. `WebworkUndoStack.labelText` resolves a label for Forge's history. `webworkUnresolvedText`, the default where nothing resolves, shows a reference's key with its parameters. `CalendarCodec.plainTextLines` takes `text:`. The framing seam reads the residual-risk statement from `tom_webwork_scripts`' resource file. `test/i18n_coverage_test.dart` and `test/auth_coverage_test.dart` (no `_auth.json`: the package shows no widget).

- A file above 1 MiB that is not text is a `{asset}` body (webwork 05a_woneb17): `webworkAssetTypes` files every other MIME type as `webworkFileAssetKind`, `webworkAddFileSection` stores it there (with the document's ceiling), `webworkFileAssetId` / `webworkFileBecomesAsset`, and `webworkReferencedAssetIds` counts it.
- Items are stored in the todo model's own form (webwork 05a_woneb15): a section's fragment and a light item's inline entry are `TomItem.toMap`, read with `TomItem.fromMap`; `item_record.dart`'s mapping is gone (`item_fragment.dart` keeps the `children` entries). `WebworkSectionCodec.fieldOrder` is `TomItem.fields` without `blocking` and `ref`; the merge merges each top-level key and only `people` and `mail` key by key. Needs `tom_todo_model` ^7.5.0.
- A file as an item (webwork 05a_woneb14): `webworkMimeTypeOf`, `webworkExtensionOf`, `webworkAddFileSection` (one undo group) and `webworkFileBody` (a `text/*`, base64 or `{asset}` body).
- The item index (webwork 05a_woneb13): `WebworkItemIndex` replaces
  `WebworkTodoIndex` — the document's todos, the folder's collaboration todos
  through `WebworkSidecarItemStore`, and further stores
  (`WebworkIndexedStore`, `reloadStores`, `followStores`, `changes`);
  `type` answered in context; every write to the item's store
  (`WebworkStoreTodoEdit` for a further store). `WebworkIndexSource` gains
  `todoFile` and `mail`. The boards' item cards come from it
  (`webworkBoardRecord` takes `items`). Smart lists:
  `webworkSmartListItems`, and the smart list's print projection
  (`webworkProjectSmartList`). `WebworkDocumentItemStore` and
  `WebworkSidecarItemStore` moved here from `tom_webwork_documents`;
  `tom_query` is taken from pub.dev (^0.2.0), `tom_todo_model` ^7.4.0.
- A collaboration todo is the item (webwork 05a_woneb12): the write-through,
  the iCalendar import and the board's anchored-card writes stamp the item's
  `updated` and `edited_by`; an imported todo keeps the creation facts the
  file states, else this import's.
- The document as an item store's backing (webwork 05a_woneb3):
  `WebworkItemOperations.itemIds` (every item, in document order),
  `containerOf(id)` (a section's parent, a light item's holder) and
  `writeItem(record, {holderId})` — an item held is replaced in place, a new
  one put into the container named, one undo step either way.
- The D2 §2.3 item operations (webwork 05a_woneb2): `WebworkItemOperations`
  on `WebworkDocument` — `item`, `holderOf`, `createItem`, `deleteItem`,
  `updateItem`, `addItemType` / `removeItemType`, `addExtension` /
  `removeExtension`, `addMembership` / `removeMembership` /
  `updateMembershipOrder`, `growItem` / `shrinkItem`, `moveItem` /
  `moveItemFrom` / `fieldsLostMovingTo` (between the document and a
  `TomItemStore`), `dependencyCycles`. Each is one undo step built on
  `updateRecord` or `setChildren`; a move's store half is a
  `WebworkStoreEdit`, recorded through the new
  `WebworkMutationRecorder.recordStoreEdit` (logged as `store.reverse` when a
  reversal is refused). `insertChild` and `moveChild` refuse a containment
  cycle, naming it (`webworkRefuseContainmentCycle`).
- Format 2.0 (webwork 05a_woneb1): a section is a `TomItem`
  (`WebworkSection extends TomItem`), written only through the mutation API
  (`WebworkDocument.updateRecord` for the record). Its kind is the enum
  `WebworkBodyKind`, derived from the stored `body_type` MIME type
  (`WebworkBodyTypes`): `richtext`, `md`, `spreadsheet`, `list` (was `todo`),
  `kanban`, `calendar`, `password`, `dataset`, `script`, `journal`,
  `mindmap`, `smartlist`, `contacts`, `container`, and `foreign` (was
  `unknown`) for a type this build does not know, kept byte for byte. The
  codec writes the item record in `TomItem.recordFields` order with its
  groups, `body_type` and `body`; the designated block scalars are
  multi-line `description`, `notes` and text bodies and a script's
  `body.source`. A list's items are inline light items in its `children`
  (`webworkInlineItems`, `WebworkChild` with an item), and an item id is
  unique in a document. KDBX parts are `item` and `password` entries; a
  non-UUID id gets a UUIDv5 entry and its `webwork.id`. The merge is per item
  id, field by field, light items included; a light item's conflict is
  recorded on its holder. A board's `type:` facet names item types; a pin is
  `#<id>` for a section and an item alike. Format 1 is refused (no
  migration). Removed: `webworkUndoSectionEdit` (use `webworkUndoMutation`),
  `WebworkSectionType`.

- Annotations are `tom_annotations`' (webwork 04e_woneb8), keyed by an
  opaque anchor: the model, the store contract with its edits, journal and
  merge, the sidecar store, the container codecs, discovery, backend
  selection and migration, the `collaboration` settings group, the
  collaboration sync unit (`TomCollaborationSyncUnit`, was
  `WebworkCollaborationSyncUnit`) and the GitHub Issues backend
  (`tom_webwork_github.dart` re-exports its `github.dart`). Every
  `WebworkAnnotation…`, `WebworkCollaboration…` and `WebworkComment…` name
  of these is now `Tom…`; the bucket `WebworkSectionAnnotations` is
  `TomAnchorAnnotations` and a bucket's `sectionId` is its `anchor`
  (`loadSection` → `loadAnchor`, `allSections` → `allAnchors`,
  `TomCollaboration.sections` → `buckets`). A scope carries its names: core
  gives Webwork's as `webworkCollaborationNames` and builds a document's
  scope with `webworkAnnotationScopeFor`. The issue body's encoding is
  `TomIssueFormat`. The stored format is unchanged. The `collaboration`
  settings group still reads a bad fragment as a `WebworkFormatException`.
- The sheet is `tom_sheet`'s (webwork 04e_woneb6): `Sheet`, `SheetColumn`,
  `SheetRow`, `SheetShift` and `SheetAxis` replace `WebworkSheet`,
  `WebworkSheetColumn`, `WebworkSheetRow`, `WebworkSheetShift` and
  `WebworkSheetAxis`; `webworkSheetNamesSection` replaces
  `WebworkSheetShift.namesSheet`, and a shift's history label is the
  `label` extension. `WebworkSheetCodec` reads and writes the body over
  `tom_sheet`'s `SheetCodec` (the section format unchanged).
- The board is `tom_board`'s (webwork 04e_woneb2): `Board`, `BoardColumn`,
  `BoardAnchor`, `BoardMilestone`, `BoardProjection`, `BoardCard` and
  `BoardDrop` replace `WebworkBoard`, `WebworkBoardColumn`,
  `WebworkCardAnchor`, `WebworkMilestone`, `WebworkBoardProjection`,
  `WebworkBoardCard` and `WebworkBoardDrop`; `boardItemProperty` replaces
  `webworkTodoProperty`. Core keeps the board section's body codec
  (`WebworkBoardCodec`, the section format unchanged) and projects a board
  over a document's sections (`webworkBoardProjection`, `webworkBoardScope`,
  `webworkBoardRecord`, `webworkBoardBlocks`, the `WebworkBoardCardFacts`
  extension).
- The D8 §5.2 `match:` grammar is `tom_query`'s `MatchGrammar` (webwork
  04e_woneb1): `WebworkMatchCondition`, `WebworkDueKeyword` and
  `WebworkBoardSortKey` are gone; core states Webwork's facets
  (`webworkMatchGrammar`, `WebworkMatchKey`, the typed `WebworkMatchFacets`,
  `webworkMatchCondition`) and sort keys (`WebworkBoardSortKeys`). The board
  section's YAML is unchanged.
- The structural operations moved to `tom_webwork_structure` (W3; webwork
  04d_woneb3): extraction, inlining, todo promotion, the annotations that
  follow them, section references, integration on save, template
  instantiation, reference relocation, ingestion, the sheet row and column
  operations across readers and anchors, and the cell clipboard. Stay here:
  the references a body holds (`section_refs.dart`), conflict resolution, the
  sheet shift as a value (`model/sheet_shift.dart`, with the new
  `WebworkSheetShift.namesSheet`) and `webworkDropPasswordSections`.
- W1 of the Webwork modules (webwork 04d_woneb2): the search index, the
  table of contents, the serialize visitor with its emitters, the slide list,
  the export backends' stream and the AI context moved to
  `tom_webwork_export` (W2); the script DOM, its content views, the splice
  and the D35 agent document tools to `tom_webwork_scripts` (W4). The block
  IR, each type's projection, the plain-text emitter, the TOC generator kinds
  and the script host contract stay here. `webworkAtomicOver` and
  `WebworkRef.located` are new.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
- swb1 validation experiment (SP-FMT): core document model with dual
  serialization — plaintext YAML bundle (directory/ZIP, per-section
  `.history/`, per-UUID merge) and KDBX container (entry-per-section,
  native history, password sections, per-file keys).
