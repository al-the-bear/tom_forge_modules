import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'forge_contacts_editor.dart';

/// The id of the contacts editor type and of its editors
/// ([ForgeEditorOfType.editorTypeId]).
const forgeContactsEditorTypeId = 'contacts';

/// The content types a vCard file is offered by in the editor picker.
const forgeContactsContentTypes = ['text/vcard', 'text/x-vcard'];

/// The contacts editor type: `.vcf` files, and content of type `text/vcard`,
/// in [ForgeContactsEditor] — the contact list, view and editor of
/// `tom_contacts_ui` over the file's vCards.
///
/// Each call makes a new type in the current scope, where its texts are
/// read, it is graded (`editors.contactsEditor`) and its editors run: an
/// application calls it in the scope it mounts this package under (by
/// default the package name, `tom_forge_contacts_editor`; the widgets' words
/// are mounted below it, `<scope>.tom_contacts_ui`) and takes it with the
/// other editor types it opens files with (the panel shell:
/// `ForgeShellComponents(editorTypes: [...])`).
ForgeKitEditorType forgeContactsEditorType() {
  final textScope = ForgeTextScope();
  return ForgeKitEditorType(
    id: forgeContactsEditorTypeId,
    label: const ForgeText.id('editors.contactsEditor.title'),
    description: const ForgeText.id('editors.contactsEditor.description'),
    extensions: const ['vcf', 'vcard'],
    contentTypes: forgeContactsContentTypes,
    icon: Icons.contacts_outlined,
    textScope: textScope,
    create: (request) => ForgeContactsEditor(
      uri: request.uri,
      content: request.content,
      module: request.module,
      api: request.api,
      textScope: textScope,
    ),
  );
}
