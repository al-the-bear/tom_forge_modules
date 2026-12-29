/// Forge's contacts editor adapter: [ForgeContactsEditor] makes the contact
/// list, view and editor of `tom_contacts_ui` a Forge editor over the kit
/// (`tom_forge_kit`), and [forgeContactsEditorType] is the editor type an
/// application opens `.vcf` files (and `text/vcard` content) with. The
/// vCard itself is `tom_contacts_model`'s `VCardCodec`.
library;

export 'src/contacts_editor_type.dart';
export 'src/forge_contacts_editor.dart';
