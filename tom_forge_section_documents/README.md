# Tom Forge Section Documents

Single-section Webwork documents in Forge, without Webwork's application: a
`.webwork` folder, a `.webwork.zip` or a `.webwork.kdbx` file whose root holds
exactly one section, opened in the editor of the section's kind and saved
back into the same container. The format is `tom_document_format`'s; the
kinds are the adapters' (`tom_forge_sheet_editor`, `tom_forge_contacts_editor`,
`tom_forge_board_editor`).

## How a document opens

`ForgeSectionDocumentsModule` claims a document of the three forms before the
host reads it as text (`openUri`), reads it — a KDBX document with its key,
asked once per session — and opens it through the editor picker as content of
the section's body type. So:

- the user's default for that body type decides which editor opens it;
- every module's choices for the type are offered (in Webforge, Webwork's
  own editors beside the kinds');
- the choice's grade holds: `read` opens the editor read-only, `none`
  withholds it.

A document of more than one section, of a body type none of the kinds takes,
or one this module cannot read, is handed on to the modules registered after this one
(`ForgeKitApi.handOnUri`): in Webforge, Webwork's own module opens it. Only
when none takes it (and, for a body type, no other module's editor opens it)
is it said so in a notice; a wrong key and an unreadable container too. Under
*Open With* every kind is offered for a document; a kind chosen for a
document of another type says so and opens nothing.

## Registering

```dart
final kinds = [
  forgeInScope('tom_forge_sheet_editor', forgeSheetSectionKind),
  forgeInScope('tom_forge_contacts_editor', forgeContactsSectionKind),
  forgeInScope('tom_forge_board_editor', forgeBoardSectionKind),
];
final module = forgeInScope(
  'tom_forge_section_documents',
  () => ForgeSectionDocumentsModule(kinds: kinds, navigatorKey: navigatorKey),
);
shell.registerModule(module);
```

Each kind is made in its own package's scope, not inside the module's.
`keyFor` answers a KDBX document's key instead of the key dialog
(`tom_credentials_ui`'s, shown over `navigatorKey`).

## A kind

`ForgeSectionKind` names a body type, an editor choice (its id is graded as
`editors.<name>Editor` in the adapter's scope) and the factory of its editor.
The editor gets a `ForgeSectionEditorRequest`: the opened
`ForgeSectionDocument` (its `body`, its `children`) and `save`, which writes a
new body (and children) into the container and says why when it fails (a
container changed since it was read, a file that cannot be written). The
editor saves itself: it answers null from `getContent()` and offers the
standard Save action, as an editor of a multi-part container does.

## Texts and authorization

The module's name and notices are this package's
(`lib/resources/tom_forge_section_documents_en.json`); it declares no element
of its own — each kind's editor is graded in its adapter's package. The key
dialog reads its words below the module's scope: an application mounts
`tom_credentials_ui` at `<module scope>.tom_credentials_ui`.

## Testing

`flutter test`: a document of each form opened and saved, a document of two
sections, a cancelled and a wrong key; in a kit test host the module's
claims, routing by body type, an open editor shown again, the key kept for
the session, choices by type and under *Open With*, a kind of another type,
and a document of two sections, also one handed on to a module registered after
this one.

## Dependencies

`tom_document_format`, `tom_kdbx_store`, `tom_file_system`,
`tom_credentials_ui`, `tom_core_kernel_base`, `tom_forge_kit`.

## License

BSD-3-Clause (see `LICENSE`).
