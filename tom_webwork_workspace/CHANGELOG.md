# Changelog

## Unreleased

- An office file or a PDF of a registered root opens in the kit's editors (webwork 07_woneb19; WF-1, WF-2): the file tab of a binary file, or of a text file no file editor takes, shows `WebworkKitFilePanel` with *Open* and *Open with…*, the root's `TomLocalFileSystem` mounted in the kit's file system so the editor works on the file's own path; a file no kit editor takes keeps the refusal.
- A todo file open in a tab registers its editor's store with the session (`WebworkAppState.todoFileStores`, from `TomTodoFileEditor.onControllerChanged`): the Todos area reads and writes the file through it, so an edit there is an edit of the tab's session (webwork 07_woneb5, D36 §7.2).
- `WebworkReportingTodoFileValidator`: a todo file's schema findings also reach the Problems list while its tab is open; `openTodo` implements the Workspace seam's (webwork 06_woneb7, D4 §2.11).

- File tabs, the quest view and the Markdown view open and change through `WebworkAppState.tabs` (webwork 06_woneb13); a remembered file tab comes back through the area layout (`webworkTabEditorFor`).

- A folder link in a file tab reveals the Workspace browser through the area layout's Documents tab (`webworkShowDocumentsTab`), the activity area being gone (webwork 06_woneb1).
- **Filter presets by id**: `WorkspaceBrowser.selectPreset` takes a preset's
  id, the settings store it, and the preset menu, the filter face and the
  filter editor show `ForgeFilterPreset.label()`, the name from
  `tom_file_session`'s resource file. A stored English name still selects its
  preset; saving or renaming a user preset refuses a built-in's id or name in
  any language (`ForgeBuiltInPresets.reservesName`). Takes `tom_file_session`
  2.0.0.
- A quest folder's todo file shows its reference entries as their records,
  read in the quests folder beside it (`tom_todo_ui`'s
  `TomTodoQuestsFolderSource`); a record opens in its own file.
- Takes `tom_todo_model ^8.0.0`, so the Webwork applications resolve on todo model 8 again (webwork todomodel8). No code named the retired `TomTodoScope.project`.
- The text and `.env` file tabs, the Markdown reader and the schema cache are made in `tom_file_editors`' scope (`webworkInPackageScope`), the todo file's transfer bar in `tom_todo_ui`'s at the root, where the roots mount their words.

## 0.1.0

- The quest view is Forge's `ForgeQuestView` (`tom_forge_quest_view`, a package without the panel shell, so the Workspace reaches no panel-shell package), shown by `WebworkQuestTab` in that package's scope; `WebworkQuestView`, `quest_files.dart` and their tests are gone (the quest folders are found with `forgeQuestFoldersUnder`, a folder's shape with `forgeIsQuestShaped`). The tree stays Webwork's own: why is in the README (C24).
- The Markdown file's rich view and its round trip are `tom_rich_text_editor`'s (`TomMarkdownWysiwyg`, `tomMarkdownRoundTrip`, `TomMarkdownRewriteText`), constructed under the scope `tom_rich_text_editor`; the package takes the module instead of `tom_webwork_documents`.
- The todo file's transfer bar is `tom_todo_ui`'s `TomTodoTransferBar`,
  constructed under the scope `tom_todo_ui` (webwork 04e_woneb3).
- Licensed under the BSD 3-Clause License, like the rest of the Tom
  workspace (kpass3). Webwork was GPL-3.0-or-later only because it used
  `tom_kdbx_store`, which used AuthPass's `kdbx`; the store is BSD-3 over
  `tom_kpasslib` (MIT) now.
