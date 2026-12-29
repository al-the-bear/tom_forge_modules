# Tom Forge Sheet Editor

Forge's sheet editor adapter: `.csv` files, and content of type
`text/csv`, in the sheet grid of `tom_sheet_ui` as a Forge editor over the kit
(`tom_forge_kit`), without the shell. The file is read and written with
`tom_sheet`'s `SheetCsvCodec` (RFC 4180; a formula is written as its text, so a file reads back to the same sheet).

An `.xlsx` workbook is not this adapter's: it opens in the office editor. A single-section Webwork sheet document opens in Webwork's own editors in Webforge (`tom_webwork_forge`); Forge's own adapters read such documents once the document format is a package Forge may depend on (webwork `07_woneb24`, `07_woneb25`).

## Registering

`forgeSheetEditorType()` makes the editor type. An application calls it in the scope
it mounts this package under (by default the package name, `tom_forge_sheet_editor`)
and takes it with its other editor types:

```dart
final components = ForgeShellComponents(
  editorTypes: [
    forgeInScope('tom_forge_sheet_editor', forgeSheetEditorType),
  ],
);
```

The editor picker then offers it for a `.csv` file and for content of
type `text/csv` (`ForgeKitEditorType.contentTypes`), whatever its URI.

## Texts and authorization

The type's name and description are this package's
(`lib/resources/tom_forge_sheet_editor_en.json`); the type is graded `editors.sheetEditor`
(`tom_forge_sheet_editor_auth.json`): graded none it is not offered, graded read
it opens read-only. The sheet grid of `tom_sheet_ui` reads its own words below the
adapter's scope: an application mounts `tom_sheet_ui` at
`<adapter scope>.tom_sheet_ui`.

## Read-only by authorization

While the editor's grade lets the user only read the file
(`authorizationReadOnly`) the grid has no editor: cells show and select, nothing changes, and *Undo* and *Redo* are refused.

## History and saving

Every change is one step of the editor's history, undone and redone by the
kit's standard editing actions. The application saves what `getContent()`
answers (comma-separated values) and calls `markClean()`; a file changed
outside the editor comes back through `replaceContent`, with a fresh
history.

## Testing

`flutter test`: the picker by extension and by content type, the grades,
editing, the history, writing back and read-only. The panel shell example
`tom_forge_lite_example` opens, edits, saves and reopens a file of this kind.

## Dependencies

`tom_sheet`, `tom_sheet_ui`, `tom_forge_kit`, `tom_forge_core`,
`tom_editors_shared`, `tom_core_kernel_base`.

## License

BSD-3-Clause (see `LICENSE`).
