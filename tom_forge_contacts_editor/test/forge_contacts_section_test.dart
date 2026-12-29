/// webwork 07_woneb25 — the contacts editor over a single-section contacts
/// document.
///
/// - CS-1: the kind is offered for the contacts body type and graded as
///   `editors.contactsDocumentEditor`; the editor shows the section's
///   contacts, an edit is one history step, Save writes the body into the
///   container and marks it clean, and the editor answers no text content.
/// - CS-2: read-only, Save is refused.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';

final _uri = Uri.directory('/w/people.webwork');

Future<ForgeSectionDocument> _document(TomFileSystem fs) async {
  final doc = TomSingleSectionDocument.create(
    rootId: 'root',
    sectionId: 'contacts',
    title: 'People',
    bodyType: TomDocumentBodyTypes.contacts,
    body: const ContactsSectionCodec().encode([
      const Contact(uid: 'urn:uuid:ada', fn: ContactValue('Ada Lovelace')),
    ]),
  );
  await fs.create(_uri, directory: true);
  await const TomBundleDocumentFormat().write(
    TomFileSystemBundleMedium(fs, _uri),
    doc.parts,
  );
  return (await ForgeSectionDocument.open(fs, _uri))!;
}

ForgeContactsEditor _editor(ForgeSectionDocument document) {
  final kind = forgeInScope(
    'tom_forge_contacts_editor',
    forgeContactsSectionKind,
  );
  return kind.create(
    ForgeSectionEditorRequest(
      document: document,
      module: ForgeTestModule(),
      save: (body, {children}) async {
        await document.save(body, children: children);
        return true;
      },
    ),
  ) as ForgeContactsEditor;
}

void main() {
  test('CS-1: the kind, an edit, Save [1229]', () async {
    final kind = forgeInScope(
      'tom_forge_contacts_editor',
      forgeContactsSectionKind,
    );
    expect(kind.bodyType, TomDocumentBodyTypes.contacts);
    expect(forgeEditorAuthId(kind.id), 'editors.contactsDocumentEditor');
    expect(kind.labelText, 'Contacts Editor (document)');

    final fs = TomMemoryFileSystem();
    final editor = _editor(await _document(fs));
    expect(editor.isSectionDocument, isTrue);
    expect(editor.getContent(), isNull);
    final ada = editor.contacts.single;
    editor.edit(ada);
    editor.finishEditing(ada.copyWith(fn: const ContactValue('Ada King')));
    expect(editor.isDirty.value, isTrue);
    expect(editor.executeAction(StandardEditingActions.undoActionId), isTrue);
    expect(editor.isDirty.value, isFalse);
    expect(editor.executeAction(StandardEditingActions.redoActionId), isTrue);

    expect(editor.executeAction(StandardEditingActions.saveActionId), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(editor.isDirty.value, isFalse);
    final stored = (await ForgeSectionDocument.open(fs, _uri))!;
    expect(
      const ContactsSectionCodec()
          .decode(stored.body! as Map)
          .single
          .displayName,
      'Ada King',
    );
  });

  test('CS-2: read-only refuses Save [1229]', () async {
    final editor = _editor(await _document(TomMemoryFileSystem()))
      ..authorizationReadOnly.value = true;
    expect(editor.executeAction(StandardEditingActions.saveActionId), isFalse);
  });
}
