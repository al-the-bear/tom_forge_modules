/// webwork 07_woneb12 — the contacts editor adapter: a vCard file in the
/// contacts widgets as a Forge editor.
///
/// - CT-1: the editor picker offers the type for a `.vcf` file and for
///   `text/vcard` content, not for other text;
/// - CT-2: the type's grade: read opens read-only, none withholds it;
/// - CT-3: the list shows the cards, a selected one its view; a contact
///   edited, added and deleted is one history step each, written back as
///   vCard, and saving marks the file clean;
/// - CT-4: read-only, the list offers no New, the view no Edit or Delete,
///   and nothing changes;
/// - CT-5: undo and redo walk the history one edit at a time, and an edit
///   after an undo ends the redo future;
/// - CT-6: the history keeps the newest 100 edits (TomUndoStack's bound).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_contacts_ui/tom_contacts_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;

const _vcf =
    'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:urn:uuid:ada\r\nFN:Ada Lovelace\r\n'
    'EMAIL:ada@example.org\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:4.0\r\nUID:urn:uuid:alan\r\nFN:Alan Turing\r\n'
    'END:VCARD\r\n';

ForgeKitEditorType _type() =>
    forgeInScope('tom_forge_contacts_editor', forgeContactsEditorType);

ForgeEditorPicker _picker(ForgeKitEditorType type) => ForgeEditorPicker(
  modules: () => const [],
  defaults: ForgeKitPreferences(),
  editorTypes: () => [type],
  choiceForType: (type) => ForgeKitEditorChoice(
    id: type.id,
    label: type.labelText,
    icon: Icons.contacts_outlined,
    open: (_) {},
  ),
);

ForgeContactsEditor _editor() => _type().create(
  ForgeKitEditorRequest(
    uri: Uri.file('/workspace/people.vcf'),
    content: _vcf,
    module: ForgeTestModule(),
  ),
) as ForgeContactsEditor;

Future<void> _pump(WidgetTester tester, ForgeContactsEditor editor) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: editor.buildMain)),
    ),
  );
  await tester.pumpAndSettle();
}

Contact _named(ForgeContactsEditor editor, String name) =>
    editor.contacts.firstWhere((c) => c.displayName == name);

void main() {
  test('CT-1: offered for .vcf files and text/vcard content [1229]', () async {
    final picker = _picker(_type());
    final byExtension = await picker.choicesFor(
      ForgeContentItem(Uri.file('/w/people.vcf')),
    );
    expect(byExtension.choices.map((c) => c.id), ['contacts']);
    final byType = await picker.choicesFor(
      ForgeContentItem(Uri.parse('memory:/card'), contentType: 'text/vcard'),
    );
    expect(byType.choices.map((c) => c.id), ['contacts']);
    final other = await picker.choicesFor(
      ForgeContentItem(Uri.file('/w/notes.txt'), contentType: 'text/plain'),
    );
    expect(other.choices, isEmpty);
  });

  test('CT-2: graded read it opens read-only, graded none it is withheld '
      '[1229]', () async {
    await withAuthGrades(
      {'tom_forge_contacts_editor.editors.contactsEditor': TomAuthState.read},
      () async {
        final choices = await _picker(_type())
            .choicesFor(ForgeContentItem(Uri.file('/w/people.vcf')));
        expect(choices.gradeOf(choices.choices.single), TomAuthState.read);
      },
    );
    await withAuthGrades(
      {'tom_forge_contacts_editor.editors.contactsEditor': TomAuthState.none},
      () async {
        final choices = await _picker(_type())
            .choicesFor(ForgeContentItem(Uri.file('/w/people.vcf')));
        expect(choices.choices, isEmpty);
        expect(choices.withheld, 1);
      },
    );
  });

  testWidgets('CT-3: the cards listed and viewed; an edit, a new contact and '
      'a delete are history steps written back as vCard [1229]', (
    tester,
  ) async {
    final editor = _editor();
    await _pump(tester, editor);
    expect(editor.title.value, 'people.vcf');
    expect(editor.contacts.map((c) => c.displayName), [
      'Ada Lovelace',
      'Alan Turing',
    ]);
    expect(editor.isDirty.value, isFalse);
    expect(find.byType(TomContactList), findsOneWidget);

    // Selecting a card in the list shows it.
    await tester.tap(find.text('Ada Lovelace'));
    await tester.pumpAndSettle();
    expect(find.byType(TomContactView), findsOneWidget);

    // Edited: the editor opens, and its result replaces the contact.
    final ada = _named(editor, 'Ada Lovelace');
    editor.edit(ada);
    await tester.pumpAndSettle();
    expect(find.byType(TomContactEditor), findsOneWidget);
    editor.finishEditing(ada.copyWith(fn: const ContactValue('Ada King')));
    await tester.pumpAndSettle();
    expect(find.byType(TomContactView), findsOneWidget);
    expect(editor.isDirty.value, isTrue);
    expect(editor.getContent(), contains('FN:Ada King'));
    expect(editor.getContent(), contains('EMAIL:ada@example.org'));

    // Added and deleted.
    editor.edit(null);
    editor.finishEditing(
      const Contact(uid: 'urn:uuid:grace', fn: ContactValue('Grace Hopper')),
    );
    editor.delete(_named(editor, 'Alan Turing'));
    expect(editor.contacts.map((c) => c.displayName), [
      'Ada King',
      'Grace Hopper',
    ]);

    // Three steps back is the file as read.
    for (var i = 0; i < 3; i++) {
      expect(editor.executeAction(_undo), isTrue);
    }
    expect(editor.isDirty.value, isFalse);
    expect(editor.executeAction(_undo), isFalse);
    expect(editor.executeAction(_redo), isTrue);
    expect(_named(editor, 'Ada King').uid, 'urn:uuid:ada');

    // The decoded file reads back to the same contacts.
    final written = editor.getContent()!;
    final back = VCardCodec().decode(written).contacts;
    expect(back.map((c) => c.displayName), ['Ada King', 'Alan Turing']);
    editor.markClean();
    expect(editor.isDirty.value, isFalse);
  });

  test('CT-5: undo and redo restore each edit in turn; an edit after an '
      'undo leaves nothing to redo [0102]', () {
    final editor = _editor();
    String name() => editor.contacts.first.displayName;
    void rename(String to) {
      final ada = editor.contacts.first;
      editor
        ..edit(ada)
        ..finishEditing(ada.copyWith(fn: ContactValue(to)));
    }

    rename('A');
    rename('B');
    rename('C');
    for (final expected in ['B', 'A', 'Ada Lovelace']) {
      expect(editor.executeAction(_undo), isTrue);
      expect(name(), expected);
    }
    expect(editor.isActionEnabled(_undo), isFalse);
    expect(editor.getContent(), _vcf);
    for (final expected in ['A', 'B', 'C']) {
      expect(editor.executeAction(_redo), isTrue);
      expect(name(), expected);
    }
    expect(editor.isActionEnabled(_redo), isFalse);

    expect(editor.executeAction(_undo), isTrue);
    expect(editor.isActionEnabled(_redo), isTrue);
    rename('D');
    expect(editor.isActionEnabled(_redo), isFalse, reason: 'future ended');
    expect(editor.executeAction(_undo), isTrue);
    expect(name(), 'B');
  });

  test('CT-6: the history keeps the newest 100 edits [0102]', () {
    final editor = _editor();
    for (var i = 1; i <= 101; i++) {
      final ada = editor.contacts.first;
      editor
        ..edit(ada)
        ..finishEditing(ada.copyWith(fn: ContactValue('Ada $i')));
    }
    var undone = 0;
    while (editor.executeAction(_undo)) {
      undone++;
    }
    expect(undone, 100);
    expect(editor.contacts.first.displayName, 'Ada 1');
  });

  testWidgets('CT-4: read-only, no New, Edit or Delete, and nothing changes '
      '[1229]', (tester) async {
    final editor = _editor();
    editor.authorizationReadOnly.value = true;
    await _pump(tester, editor);
    expect(
      tester.widget<TomContactList>(find.byType(TomContactList)).onNew,
      isNull,
    );
    await tester.tap(find.text('Alan Turing'));
    await tester.pumpAndSettle();
    final view = tester.widget<TomContactView>(find.byType(TomContactView));
    expect(view.onEdit, isNull);
    expect(view.onDelete, isNull);

    final alan = _named(editor, 'Alan Turing');
    editor.edit(alan);
    editor.delete(alan);
    editor.finishEditing(alan.copyWith(fn: const ContactValue('X')));
    expect(editor.contacts.map((c) => c.displayName), [
      'Ada Lovelace',
      'Alan Turing',
    ]);
    expect(editor.isDirty.value, isFalse);
    expect(editor.capabilities.isReadOnly, isTrue);
  });
}
