# Changelog

## Unreleased

- The rendered log (`tom_file_editors`' `TomMarkdownRendered`) is made in `tom_file_editors`' scope at the root (`TomFileEditorTexts.atRoot`), where the hosts mount its words.

## 0.1.0

- The quest view (`ForgeQuestView`, its controller and catalogue, the todo
  source, the quest-folder walk) in a package of its own, without the panel
  shell: moved from `tom_forge_quests`, which keeps `ForgeQuestViewModule`
  and the quest applications. Its texts and declarations (`views.questView`,
  `questLog`) moved with it.
