# Changelog

## 0.3.0

- The quest view (`ForgeQuestView`, its catalogue and controller, the todo
  source, `forgeQuestFoldersUnder` and `forgeIsQuestShaped`) moved to the
  package `tom_forge_quest_view`, which takes no panel shell, with its texts
  and declarations (`views.questView`, `questLog`); this package re-exports
  it. `ForgeQuestViewModule` stays here and constructs the view in that
  package's scope (`forgeQuestViewScope`), beside its own: an application
  mounts `tom_forge_quest_view` too.

## Unreleased

- **Widgets render their own parameterised texts.** `forgeQuestContainerPlaceholder` answers the placeholder's `TomText` (its `tomId` and the quest as `params`) instead of a string; the quest log's truncated-file line is a `TomText` with its parameters.
- **Texts and authorization in the package's resource files**
  (`lib/resources/tom_forge_quests_en.json`, `_auth.json`), read and graded
  in the scope the modules are made in; the factory, lifecycle and
  placeholder views of the quest applications and the quest view take a
  `textScope`. `ForgeQuestLogTab.label`, `ForgeCurrentPromptVariant.label`
  and `ForgeQuestContainer.label` / `.what` are gone:
  `forgeQuestLogTabLabel`, `forgeCurrentPromptVariantLabel`,
  `forgeQuestContainerName` and `forgeQuestContainerPlaceholder` read them
  (a choice is one entry, not a sentence built from enum names). Tabs,
  selects, the area tabs and *Open file* are graded on their own.

## 0.2.0

- The quest view as a kit view: `ForgeQuestView` (with `.forApi`) over a
  quest folder's AI files — the VS Code extension's Logs panel tabs with the
  session and Current Prompt selectors, the newest 256 KiB of each file read
  from the end it grows at, refreshed on change (poll, the file system's
  changes, optionally its watch), a missing file said, files and todos opened
  through the kit. The tab catalogue `forgeQuestLogFile`,
  `forgeQuestSessions` and `forgeQuestFoldersUnder`; the Todos tab's
  `ForgeQuestTodoSource` and `ForgeFolderFileSystem`. `ForgeQuestViewModule`
  contributes it with the placement hint `forgeQuestViewPlacement`
  (`forge.view.quest`). New dependencies: `path`, `tom_file_editors`,
  `tom_todo_ui`.

## 0.1.0

- The quest application frame before the quest runtime: `ForgeQuestsModule`
  (the `quest` application factory, at most one application per quest, and
  the Open Quest picker over `_ai/quests/`), the frame with placeholder views
  for @TOM, @TOM WS, @CHAT and @WS, and `ForgeQuestApplicationLifecycle`.
