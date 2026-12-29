# Tom Forge Board Editor

Forge's board editor adapter: the kanban board of a single-section Webwork
document — a `.webwork` folder, a `.webwork.zip` or a `.webwork.kdbx` file
whose root holds one kanban section — in the board of `tom_board_ui`, as a
Forge editor over the kit (`tom_forge_kit`), without the shell.

The board is the section's kanban body, read and written with `tom_board`'s
`BoardCodec`: condition columns (a `match:` condition in `boardMatchGrammar`)
and manual columns (pinned cards). The cards are the section's inline items.
Adding, renaming and removing a column, editing its condition, pinning a
card, and dropping a card into a condition column — which changes the item's
status or priority so that it matches (`BoardDrop`) and un-pins it — are each
one step of the editor's history.

## Registering

`forgeBoardSectionKind()` makes the board kind. An application makes it in
the scope it mounts this package under (by default the package name,
`tom_forge_board_editor`) and hands it to `tom_forge_section_documents`'
`ForgeSectionDocumentsModule`:

```dart
final module = forgeInScope(
  'tom_forge_section_documents',
  () => ForgeSectionDocumentsModule(
    kinds: [forgeInScope('tom_forge_board_editor', forgeBoardSectionKind)],
    navigatorKey: navigatorKey,
  ),
);
```

It is offered for content of the kanban body type.

## Texts and authorization

The kind's name, description and the condition editor's facet names are this
package's (`lib/resources/tom_forge_board_editor_en.json`); the kind is graded
`editors.boardDocumentEditor` (`tom_forge_board_editor_auth.json`): graded
none it is not offered, graded read it opens read-only. The board of
`tom_board_ui` reads its own words below the adapter's scope: an application
mounts `tom_board_ui` at `<adapter scope>.tom_board_ui`.

## History and saving

Every change is one step of the editor's history, undone and redone by the
kit's standard editing actions. The editor saves the document itself: *Save*
writes the body and the section's items into the same container, keeping the
history, the section's reference slots and everything else the container
holds; `getContent()` answers null. While the user may only read the
document the board is read-only and *Undo*, *Redo* and *Save* are refused.

## Testing

`flutter test`: a drop into a condition column (the item changed, the pin
gone), a column added, the history, saving, read-only. The panel shell
example `tom_forge_lite_example` opens, edits, saves and reopens a board
document in each of the three forms.

## Dependencies

`tom_board`, `tom_board_ui`, `tom_todo_model`, `tom_forge_section_documents`,
`tom_document_format`, `tom_forge_kit`, `tom_forge_core`,
`tom_editors_shared`, `tom_core_kernel_base`.

## License

BSD-3-Clause (see `LICENSE`).
