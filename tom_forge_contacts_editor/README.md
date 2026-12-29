# Tom Forge Contacts Editor

Forge's contacts editor adapter: `.vcf` files, and content of type
`text/vcard`, in the contact list, view and editor of `tom_contacts_ui` as a Forge editor over the kit
(`tom_forge_kit`), without the shell. The file is read and written with
`tom_contacts_model`'s `VCardCodec` (vCard 4.0; properties the record does not name are kept).

The list stands beside the selected contact; *New*, *Edit* and *Delete* change the contacts. A single-section Webwork contacts document opens in Webwork's own editors in Webforge (`tom_webwork_forge`); Forge's own adapters read such documents once the document format is a package Forge may depend on (webwork `07_woneb24`, `07_woneb25`).

## Registering

`forgeContactsEditorType()` makes the editor type. An application calls it in the scope
it mounts this package under (by default the package name, `tom_forge_contacts_editor`)
and takes it with its other editor types:

```dart
final components = ForgeShellComponents(
  editorTypes: [
    forgeInScope('tom_forge_contacts_editor', forgeContactsEditorType),
  ],
);
```

The editor picker then offers it for a `.vcf` file and for content of
type `text/vcard` (`ForgeKitEditorType.contentTypes`), whatever its URI.

## Texts and authorization

The type's name and description are this package's
(`lib/resources/tom_forge_contacts_editor_en.json`); the type is graded `editors.contactsEditor`
(`tom_forge_contacts_editor_auth.json`): graded none it is not offered, graded read
it opens read-only. The contact list, view and editor of `tom_contacts_ui` reads its own words below the
adapter's scope: an application mounts `tom_contacts_ui` at
`<adapter scope>.tom_contacts_ui`.

## Read-only by authorization

While the editor's grade lets the user only read the file
(`authorizationReadOnly`) the list offers no *New*, the view no *Edit* and no *Delete*, an open editor is read-only, and *Undo* and *Redo* are refused.

## History and saving

Every change is one step of the editor's history, undone and redone by the
kit's standard editing actions. The application saves what `getContent()`
answers (vCard 4.0) and calls `markClean()`; a file changed
outside the editor comes back through `replaceContent`, with a fresh
history.

## Testing

`flutter test`: the picker by extension and by content type, the grades,
editing, the history, writing back and read-only. The panel shell example
`tom_forge_lite_example` opens, edits, saves and reopens a file of this kind.

## Dependencies

`tom_contacts_model`, `tom_contacts_ui`, `tom_forge_kit`, `tom_forge_core`,
`tom_editors_shared`, `tom_core_kernel_base`.

## License

BSD-3-Clause (see `LICENSE`).
