# Tom Forge Sheet Editor

Forge's sheet editor adapter: `.csv` files, and content of type
`text/csv`, in the sheet grid of `tom_sheet_ui` as a Forge editor over the kit
(`tom_forge_kit`), without the shell. The file is read and written with
`tom_sheet`'s `SheetCsvCodec` (RFC 4180; a formula is written as its text, so a file reads back to the same sheet).

It also opens the spreadsheet of a single-section Webwork document (below). An `.xlsx` workbook is not this adapter's: it opens in the office editor.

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

## Single-section Webwork documents

`forgeSheetSectionKind()` makes the spreadsheet kind of single-section Webwork documents: a `.webwork` folder, a `.webwork.zip` or a `.webwork.kdbx` file whose root holds one spreadsheet section, read and written with `tom_document_format`. An application makes it in the scope it mounts this package under and hands it to `tom_forge_section_documents`' `ForgeSectionDocumentsModule`, which opens such a document through the editor picker as content of the section's body type:

```dart
final kinds = [
  forgeInScope('tom_forge_sheet_editor', forgeSheetSectionKind),
];
final module = forgeInScope(
  'tom_forge_section_documents',
  () => ForgeSectionDocumentsModule(kinds: kinds, navigatorKey: navigatorKey),
);
```

The kind is offered for content of the spreadsheet body type, graded `editors.sheetDocumentEditor` (its title and description in this package's texts). The editor (`ForgeSheetEditor.document`) reads the section's body (`tom_sheet`'s `SheetCodec`) and saves the document itself: *Save* writes the body into the same container, keeping the history and everything else it holds; `getContent()` answers null.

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
editing, the history, writing back and read-only, and a single-section
document edited and saved. The panel shell example `tom_forge_lite_example`
opens, edits, saves and reopens a file of this kind, and a sheet document in
each of the three forms.

## Dependencies

`tom_sheet`, `tom_sheet_ui`, `tom_forge_kit`, `tom_forge_core`,
`tom_editors_shared`, `tom_core_kernel_base`, `tom_forge_section_documents`,
`tom_document_format`.

## License

BSD-3-Clause (see `LICENSE`).
