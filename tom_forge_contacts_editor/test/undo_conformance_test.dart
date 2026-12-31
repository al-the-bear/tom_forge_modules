/// The contacts editor under Forge's undo conformance harness (the history
/// contract, `editor_component_contract.md` §2).
///
/// The document is a vCard file of one contact whose formatted name holds
/// the harness's text: typing is an edit of that contact (one step of the
/// history, as a finished contact edit is), and what a view shows is the
/// name of the contact its list draws. Skipped, with the reason: the caret
/// check (the editor edits contacts in a form, it has no text caret of its
/// own).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart';
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';

/// A vCard file of one contact named [name].
String _card(String name) =>
    'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:urn:uuid:undo\r\nFN:$name\r\n'
    'END:VCARD\r\n';

String _nameOf(List<Contact> contacts) => contacts.single.fn?.value ?? '';

/// Drives a [ForgeContactsEditor] through the checks over one contact's
/// formatted name.
class _ContactsSubject extends ForgeUndoSubject {
  _ContactsSubject(String savedText)
    : editor = forgeInScope(
        'tom_forge_contacts_editor',
        () => ForgeContactsEditor(
          uri: Uri.file('/workspace/undo.vcf'),
          content: _card(savedText),
          module: ForgeTestModule(),
        ),
      );

  @override
  final ForgeContactsEditor editor;

  @override
  Future<void> type(WidgetTester tester, String text) async {
    final contact = editor.contacts.single;
    editor
      ..edit(contact)
      ..finishEditing(
        contact.copyWith(fn: ContactValue(_nameOf(editor.contacts) + text)),
      );
    await tester.pump();
  }

  @override
  String textOf(WidgetTester tester) => _nameOf(editor.contacts);

  @override
  String textOfView(WidgetTester tester, Finder view) => _nameOf(
    tester
        .widget<TomContactList>(
          find.descendant(of: view, matching: find.byType(TomContactList)),
        )
        .contacts,
  );

  @override
  String contentFor(String text) => _card(text);
}

void main() {
  // The split check shows two editors side by side, each a list and a
  // contact: a wide surface, as the editor gets in an application.
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view
      ..physicalSize = const Size(2400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  });

  runForgeUndoConformance(
    'Contacts editor',
    _ContactsSubject.new,
    skip: const {
      ForgeUndoCheck.caretAfterUndoAndRedo:
          'the editor edits a contact in a form and holds no text caret: '
          'undo restores the contacts, the form is built again',
    },
  );
}
