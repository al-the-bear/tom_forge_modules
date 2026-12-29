// webwork 07_woneb25 — single-section Webwork documents in Tom Forge's light
// shell, through Forge's own adapters: a sheet, a contacts and a board
// document, each as a `.webwork` folder, a `.webwork.zip` and a
// `.webwork.kdbx` file, opened through the host (the module claims it
// before the text read), edited, saved through the shell's Save, and opened
// again in a new shell with the edit. The picker offers each kind by the
// section's body type; a read grade opens the document read-only; a document
// of more than one section opens in no adapter and is said so.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key;
import 'package:tom_board/tom_board.dart';
import 'package:tom_contacts_model/tom_contacts_model.dart';
import 'package:tom_document_format/kdbx.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_board_editor/tom_forge_board_editor.dart';
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_lite_example/main.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_formula/tom_formula.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:tom_sheet_ui/tom_sheet_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import 'support/lite_steps.dart';

final _now = DateTime.utc(2026, 12, 29, 10);
Credentials _key() => Credentials(ProtectedValue.fromString('lite-key'));

TomSingleSectionDocument _sheetDocument() => TomSingleSectionDocument.create(
  rootId: 'root-sheet',
  sectionId: 'sheet-1',
  title: 'Stock',
  bodyType: TomDocumentBodyTypes.spreadsheet,
  body: {
    'columns': [
      {'key': 'A'},
      {'key': 'B'},
    ],
    'cells': {
      'A1': {'value': 'Item'},
      'B1': {'value': 5},
    },
  },
  now: _now,
);

TomSingleSectionDocument _contactsDocument() => TomSingleSectionDocument.create(
  rootId: 'root-contacts',
  sectionId: 'contacts-1',
  title: 'People',
  bodyType: TomDocumentBodyTypes.contacts,
  body: const ContactsSectionCodec().encode([
    const Contact(uid: 'urn:uuid:ada', fn: ContactValue('Ada Lovelace')),
  ]),
  now: _now,
);

TomSingleSectionDocument _boardDocument() => TomSingleSectionDocument.create(
  rootId: 'root-board',
  sectionId: 'board-1',
  title: 'Work',
  bodyType: TomDocumentBodyTypes.kanban,
  body: {
    'columns': [
      {
        'name': 'Open',
        'match': {'status': 'not-started'},
      },
      {
        'name': 'Done',
        'match': {'status': 'completed'},
      },
    ],
  },
  children: [
    {
      'id': 'task-1',
      'title': 'Write the report',
      'created': '2026-12-29T10:00:00Z',
      'updated': '2026-12-29T10:00:00Z',
    },
  ],
  now: _now,
);

/// Writes [document] at [uri] in its form.
Future<void> _store(
  TomFileSystem files,
  Uri uri,
  TomSingleSectionDocument document,
) async {
  const bundle = TomBundleDocumentFormat();
  switch (TomDocumentForm.of(uri)!) {
    case TomDocumentForm.folder:
      await files.create(uri, directory: true);
      await bundle.write(
        TomFileSystemBundleMedium(files, uri),
        document.parts,
        now: _now,
      );
    case TomDocumentForm.zip:
      await files.write(
        uri,
        await bundle.writeZip(null, document.parts, now: _now),
      );
    case TomDocumentForm.kdbx:
      final file = const TomKdbxDocumentFormat().create(document.parts, _key());
      await files.write(uri, Uint8List.fromList(await file.save()));
  }
}

/// The single-section document stored at [uri].
Future<TomSingleSectionDocument> _read(TomFileSystem files, Uri uri) async {
  final parts = TomDocumentForm.of(uri) == TomDocumentForm.kdbx
      ? (await TomKdbxDocumentFiles().read(files, uri, _key())).parts
      : (await const TomDocumentFiles().read(files, uri)).parts;
  return TomSingleSectionDocument.of(parts)!;
}

Future<LiteForgeShell> _shell(
  WidgetTester tester,
  TomMemoryFileSystem files,
) async {
  final lite = LiteForgeShell.compose(
    fileSystem: files,
    workspaceRoot: '/workspace',
    stateStore: ForgeMemoryStateStore(),
    documentKey: (_) async => _key(),
  );
  await tester.pumpWidget(LiteForgeApp(lite: lite));
  await tester.pumpAndSettle();
  return lite;
}

/// Opens [uri] through the host, as Open and a double click do, and answers
/// the editor shown for it.
Future<ForgeEditor> _open(
  WidgetTester tester,
  LiteForgeShell lite,
  Uri uri,
) async {
  await tester.runAsync(() => lite.shell.openFile(uri));
  final notices = lite.shell.notifications as DefaultNotificationManager;
  await pumpUntil(
    tester,
    () =>
        lite.shell.systemState.activeEditor?.uri == uri ||
        notices.history.value.isNotEmpty,
    what: '$uri to open',
  );
  expect(
    notices.history.value.map((n) => n.message),
    isEmpty,
    reason: 'opening $uri',
  );
  await pumpUntil(
    tester,
    () => lite.shell.systemState.activeEditor?.uri == uri,
    what: '$uri to open',
  );
  await tester.pumpAndSettle();
  return lite.shell.systemState.activeEditor!;
}

/// Saves the active editor through the shell's Save and waits for it.
Future<void> _save(
  WidgetTester tester,
  LiteForgeShell lite,
  ForgeEditor editor,
) async {
  expect(lite.shell.executeAction('file.save'), isTrue);
  await pumpUntil(tester, () => !editor.isDirty.value, what: 'the save');
}

const _forms = ['webwork', 'webwork.zip', 'webwork.kdbx'];

Uri _uri(String name, String form) => form == 'webwork'
    ? Uri.directory('/workspace/$name.$form')
    : Uri.file('/workspace/$name.$form');

void main() {
  testWidgets('LITE-6: a sheet document in each form opens in the sheet '
      'editor, is edited, saved and seen again in a new shell [1229]', (
    tester,
  ) async {
    await prepareSurface(tester);
    for (final form in _forms) {
      final files = TomMemoryFileSystem();
      final uri = _uri('stock', form);
      await tester.runAsync(() => _store(files, uri, _sheetDocument()));
      var lite = await _shell(tester, files);
      final editor = await _open(tester, lite, uri);
      expect(editor, isA<ForgeSheetEditor>(), reason: form);
      expect((editor as ForgeSheetEditor).isSectionDocument, isTrue);
      expect(editor.getContent(), isNull);

      final grid = tester.widget<TomSheetGrid>(
        find.byKey(const Key('forge-sheet-grid')),
      );
      final b1 = CellAddress.parse('B1');
      await grid.editor!.paste(SheetClip.fromText('7', at: b1), b1);
      await tester.pumpAndSettle();
      expect(editor.isDirty.value, isTrue);
      await _save(tester, lite, editor);
      final stored = (await tester.runAsync(() => _read(files, uri)))!;
      expect(((stored.body! as Map)['cells'] as Map)['B1'], {
        'value': 7,
      }, reason: form);

      lite = await _shell(tester, files);
      final again = await _open(tester, lite, uri) as ForgeSheetEditor;
      expect(again.sheet.cells[b1]!.value, 7, reason: form);
      expect(again.isDirty.value, isFalse);
    }
  });

  testWidgets('LITE-7: a contacts document in each form opens in the '
      'contacts editor, is edited, saved and seen again [1229]', (
    tester,
  ) async {
    await prepareSurface(tester);
    for (final form in _forms) {
      final files = TomMemoryFileSystem();
      final uri = _uri('people', form);
      await tester.runAsync(() => _store(files, uri, _contactsDocument()));
      var lite = await _shell(tester, files);
      final editor = await _open(tester, lite, uri);
      expect(editor, isA<ForgeContactsEditor>(), reason: form);
      final contacts = editor as ForgeContactsEditor;
      final ada = contacts.contacts.single;
      contacts.edit(ada);
      contacts.finishEditing(ada.copyWith(fn: const ContactValue('Ada King')));
      await tester.pumpAndSettle();
      await _save(tester, lite, contacts);
      final stored = (await tester.runAsync(() => _read(files, uri)))!;
      expect(
        const ContactsSectionCodec()
            .decode(stored.body! as Map)
            .single
            .displayName,
        'Ada King',
        reason: form,
      );

      lite = await _shell(tester, files);
      final again = await _open(tester, lite, uri) as ForgeContactsEditor;
      expect(again.contacts.single.displayName, 'Ada King', reason: form);
    }
  });

  testWidgets('LITE-8: a board document in each form opens in the board '
      'editor; a card dropped into Done is completed, saved and seen again '
      '[1229]', (tester) async {
    await prepareSurface(tester);
    for (final form in _forms) {
      final files = TomMemoryFileSystem();
      final uri = _uri('work', form);
      await tester.runAsync(() => _store(files, uri, _boardDocument()));
      var lite = await _shell(tester, files);
      final editor = await _open(tester, lite, uri);
      expect(editor, isA<ForgeBoardEditor>(), reason: form);
      final board = editor as ForgeBoardEditor;
      final projection = board.projection;
      final card = projection.columns.first.cards.single;
      expect(card.item!.headline, 'Write the report');
      final plan = BoardDrop.plan(
        column: projection.board.columns[1],
        item: card.item!,
        record: card.record!,
        today: _now,
      );
      expect(plan.accepted, isTrue);
      board.applyDrop(card, plan);
      await tester.pumpAndSettle();
      expect(board.projection.columns[1].cards.single.itemId, 'task-1');
      await _save(tester, lite, board);
      final stored = (await tester.runAsync(() => _read(files, uri)))!;
      final child = stored.children.single as Map;
      expect(child['status'], 'completed', reason: form);

      lite = await _shell(tester, files);
      final again = await _open(tester, lite, uri) as ForgeBoardEditor;
      expect(again.items.single.status, TomTodoStatus.completed);
      expect(again.projection.columns[1].cards, hasLength(1));
    }
  });

  testWidgets('LITE-9: the picker offers each kind by body type; a read grade '
      'opens the document read-only [1229]', (tester) async {
    await prepareSurface(tester);
    final files = TomMemoryFileSystem();
    final uri = _uri('stock', 'webwork.zip');
    await tester.runAsync(() => _store(files, uri, _sheetDocument()));
    final lite = await _shell(tester, files);
    final picker = lite.shell.editorPicker;
    for (final (type, id) in [
      (TomDocumentBodyTypes.spreadsheet, forgeSheetSectionKindId),
      (TomDocumentBodyTypes.contacts, forgeContactsSectionKindId),
      (TomDocumentBodyTypes.kanban, forgeBoardSectionKindId),
    ]) {
      final choices = (await tester.runAsync(
        () => picker.choicesFor(ForgeContentItem(uri, contentType: type)),
      ))!;
      expect(choices.choices.map((c) => c.id), contains(id), reason: type);
    }
    await withAuthGrades(
      {'tom_forge_sheet_editor.editors.sheetDocumentEditor': TomAuthState.read},
      () async {
        final editor = await _open(tester, lite, uri);
        expect(editor.authorizationReadOnly.value, isTrue);
        expect(
          editor.isActionEnabled(StandardEditingActions.saveActionId),
          isFalse,
        );
        expect(
          editor.executeAction(StandardEditingActions.saveActionId),
          isFalse,
        );
      },
    );
  });

  testWidgets('LITE-10: a document of two sections opens in no adapter and '
      'is said so [1229]', (tester) async {
    await prepareSurface(tester);
    final files = TomMemoryFileSystem();
    final uri = _uri('two', 'webwork.zip');
    final two = _sheetDocument().parts.withRecords([
      {
        'id': 'root-sheet',
        'item_types': <Object?>[],
        'title': 'Stock',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'children': [
          {r'$ref': '#sheet-1'},
          {r'$ref': '#sheet-2'},
        ],
      },
      {
        'id': 'sheet-2',
        'item_types': <Object?>[],
        'title': 'More',
        'created': '2026-12-29T10:00:00Z',
        'updated': '2026-12-29T10:00:00Z',
        'body_type': TomDocumentBodyTypes.spreadsheet,
      },
    ]);
    await tester.runAsync(
      () async => files.write(
        uri,
        await const TomBundleDocumentFormat().writeZip(null, two),
      ),
    );
    final lite = await _shell(tester, files);
    await tester.runAsync(() => lite.shell.openFile(uri));
    final notifications =
        lite.shell.notifications as DefaultNotificationManager;
    await pumpUntil(
      tester,
      () => notifications.history.value.isNotEmpty,
      what: 'the notice',
    );
    expect(
      notifications.history.value.first.message,
      contains('two.webwork.zip'),
    );
    expect(lite.shell.systemState.activeEditor?.uri, isNot(uri));
  });
}
