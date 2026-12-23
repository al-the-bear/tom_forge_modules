# Changelog

## 0.1.0

- A script's DOM hands it the reader's words (webwork scriptmarkers1): `WebworkDomContext.text` (default `webworkUnresolvedText`) resolves what the walk writes into `expandedLines` / `expandedText` (a marker for a reference it cannot expand); the host sends the installed Tom Core texts with each run (`WebworkScriptPayload.texts`), the worker installs them, and a `WebworkDomException` that ends a run reaches its error as the resolved `userMessage` (kind `WebworkDomException`). `webworkInstalledText` is the one resolver of a `ForgeText` from the installed texts. Depends on `tom_core_kernel_base`.
- Takes `tom_todo_model ^8.0.0` and `tom_d4rt_dcli ^2.11.0` (its bridges regenerated on todo model 8), so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- Texts as references (webwork 05d_woneb3): `WebworkDomException(message, userMessage)`, the splice refusals, the agent tools' labels and the D35 §5.4 residual-risk statement (`webworkAgentResidualRiskStatement`) are `WebworkScriptsText` references; the grant compares the statement resolved (`webworkAgentExecutionGrant(text)`, `webworkAgentInvocationWithScriptExecution(text:)`). Coverage tests added.

- The D2 §2.3 item operations in the DOM (webwork 05a_woneb2): `Document`
  answers `item(id)` and takes `createItem`, `deleteItem`, `addItemType`,
  `removeItemType`, `addExtension`, `removeExtension`, `addMembership`,
  `removeMembership`, `updateMembershipOrder`, `growItem` and `shrinkItem`,
  each one DOM command; a scoped handle answers an item in a hidden section
  as an unknown id. `ChildSlot` answers `isInline` and `item` for a list's
  light item; `TodoItem` answers `headline`, `itemTypes` and `memberships`.
  The agent audit names `createItem`'s holder. `script_api` regenerated.
- Format 2.0 (webwork 05a_woneb1): section kinds are `WebworkBodyKind`
  (`richtext`, `list`, … — what `webwork_create_section` and the DOM's
  `createSection` take); the section handle has `inlineItems` and
  `setListItems` (DOM command `updateListItems`, which the list view writes
  with); `md`, `journal`, `mindmap`, `smartlist` and `contacts` have the
  bodyless typed view; `script_api` regenerated.
- The board model is `tom_board`'s (webwork 04e_woneb2).
- The DOM's template instantiation and sheet row and column commands call
  `tom_webwork_structure` (W3; webwork 04d_woneb3).
- W4 of the Webwork modules (webwork 04d_woneb2): the script DOM, its
  content views, the splice, `WebworkScriptContext` and the D35 agent
  document tools moved here from `tom_webwork_core`. Two entry points: the
  default `tom_webwork_scripts.dart` is interpreter-free, and `d4rt.dart`
  holds the host, its worker, the bridges and the D4rt formula backend.
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
