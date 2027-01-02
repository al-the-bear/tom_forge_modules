# Changelog

## Unreleased

- The history runs on `TomUndoStack` (from `tom_editors_shared`): each edit is the contacts before and after it, and the history keeps the newest 100 edits, as every other editor's does (tom_forge forgeundo1).

## 0.1.0

- The contacts kind of single-section Webwork documents (webwork 07_woneb25): `forgeContactsSectionKind` and `ForgeContactsEditor.document`, which reads a contacts section's body (`ContactsSectionCodec`) from a `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` file and saves it back itself; graded `editors.contactsDocumentEditor`.
- The contacts editor adapter (webwork 07_woneb12): `forgeContactsEditorType`, the `.vcf` editor type offered by extension and by content type (`text/vcard`), and `ForgeContactsEditor` over the kit, with its history, read-only grade, texts and authorization.
