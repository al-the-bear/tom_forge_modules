# Changelog

## Unreleased

- The text editor (`tom_file_editors`' `TomTextFileEditor`) is made in `tom_file_editors`' scope at the root (`TomFileEditorTexts.atRoot`), where Tom Forge's hosts mount its words and grades.

- **Read-only by authorization.** While `authorizationReadOnly` is set the
  source is read-only (`TomTextFileEditor.readOnly`), undo, redo and save
  answer `isActionEnabled` false (also through the application's actions
  and the source's own keys), `insertText`, `replaceRange`, `deleteRange`
  and `replaceAll` change nothing, `capabilities.isReadOnly` and
  `stateSnapshot` report it; copy, selection, find and navigation keep
  working. `insertText` no longer fails on a caret an undo left past the
  end of the text.
- **Texts in the package's resource file**
  (`lib/resources/tom_forge_plain_text_editor_en.json`): the history label of
  the editor's own edits, read in the scope the editor was constructed in
  (`textScope`, a new constructor parameter); the tab title is the file's
  name (the untitled `Text` is gone). Its callers construct it in the scope
  `tom_forge_plain_text_editor`.

## 0.1.0

- `ForgePlainTextEditor`, the plain-text editor the panel shell falls back
  to, as an adapter of its own over the kit: `tom_file_editors`'
  `TomTextFileEditor` in a `ForgeSessionFileFrame`, replacing the shell's own
  `ForgePlainTextEditor` with every feature kept (the session's one history
  and typing pause, dirty state, the save that checks the disk, the external
  change choice, read-only files, the text editor API, find through the
  application's find bar, the keys through the application's binding table,
  the undo depth setting) and the encoding and line endings now named in the
  header. It takes a `ForgeKitModule` (and optionally the `ForgeKitApi`,
  `api:`) where it took the shell's `ForgeModule`.
- `ForgePlainTextHighlighter`: the JSON, XML, CSS and SQL highlighting the
  shell's editor had, through the `SyntaxHighlighter` interface.
