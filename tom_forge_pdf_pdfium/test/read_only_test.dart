/// The PDFium editor under the authorization grade `read`
/// (`ForgeEditor.authorizationReadOnly`): the document takes no annotation
/// or form edit, save, undo and redo are refused, the tool bar's buttons
/// that change the document are greyed out with the not-permitted tooltip,
/// finding and copying work, unsaved edits stay; once the value is false the
/// document is editable again.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_pdf_pdfium/tom_forge_pdf_pdfium.dart';
import 'package:tom_pdf_editor/testing.dart';
import 'package:tom_pdf_editor/tom_pdf_editor.dart';

import 'support/workspace.dart';

// The component words its own not-permitted text
// (`common.notPermittedText.label` of its package); the adapter passes none.
const _componentTip = 'You may not change this';

const _save = StandardEditingActions.saveActionId;
const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;
const _copy = StandardEditingActions.copyActionId;

/// The tool bar's buttons that change the document.
const _editingButtons = [
  'pdf-tool-highlight',
  'pdf-tool-note',
  'pdf-tool-ink',
  'pdf-undo',
  'pdf-redo',
];

/// The [T] at or below [finder]: a key on a Tom component names the
/// component, the Flutter widget it draws is below it.
T _under<T extends Widget>(WidgetTester tester, Finder finder) =>
    tester.widget<T>(
      find
          .descendant(
            of: finder,
            matching: find.byWidgetPredicate((w) => w is T),
            matchRoot: true,
          )
          .first,
    );

void main() {
  late List<String> copied;

  setUp(() {
    copied = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  /// A one-page form document with a check box at (200, 300)-(220, 320).
  (Workspace, Uri, FakeFormField) formWorkspace() {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    final agree = FakeFormField(
      page: 0,
      name: 'agree',
      type: PdfFieldType.checkbox,
      rect: const PdfRect(200, 300, 220, 320),
    );
    w.docs['/docs/a.pdf'] = FakePdfDocument(
      pages: const [PdfPageSize(300, 400)],
      texts: const ['page text'],
      formType: PdfFormType.acroForm,
      fields: [agree],
    );
    return (w, a, agree);
  }

  void expectGreyed(WidgetTester tester, {required bool greyed}) {
    final tip = _componentTip;
    for (final key in _editingButtons) {
      final button = _under<IconButton>(tester, find.byKey(ValueKey(key)));
      if (greyed) {
        expect(button.onPressed, isNull, reason: key);
        expect(button.tooltip, tip, reason: key);
      } else {
        expect(button.tooltip, isNot(tip), reason: key);
      }
    }
  }

  testWidgets('FPDF-RO-1: opened with authorizationReadOnly true, the '
      'document takes no annotation or form edit, save is disabled and '
      'refused, the editing buttons are greyed out with the not-permitted '
      'tooltip, find and copy work; once the value is false it is editable '
      'again', (tester) async {
    final (w, a, agree) = formWorkspace();
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgePdfEditor;
    editor.authorizationReadOnly.value = true;
    await w.show(tester, editor);
    final c = editor.controller;
    expect(c.state, TomPdfEditorState.open);
    expect(c.isReadOnly, isTrue);
    expect(c.readOnlyReason, TomPdfReadOnlyReason.hostAsked);
    expect(c.readOnlyTooltip, _componentTip);
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(forgeEditorRefuses(editor, _undo), isTrue);
    expect(forgeEditorRefuses(editor, _copy), isFalse);

    // No annotation edit, no form edit.
    expect(await c.addNote(0, 50, 50, 'refused'), isNull);
    c.setTool(PdfAnnotationTool.ink);
    expect(c.tool, PdfAnnotationTool.select);
    expect(await c.formClick(0, 210, 310), isFalse);
    expect(agree.checked, isFalse);
    expect(w.engine.calls.where((x) => x.startsWith('formClick')), isEmpty);
    await tester.pumpAndSettle();
    expect(c.annotationsOn(0), isEmpty);
    expect(editor.isDirty.value, isFalse);

    // Save disabled and refused.
    expect(editor.isActionEnabled(_save), isFalse);
    await c.save();
    expect(
      String.fromCharCodes(w.files.read('/docs/a.pdf')!),
      '%PDF-/docs/a.pdf',
    );
    expectGreyed(tester, greyed: true);

    // Find and copy work.
    editor.find('text');
    await tester.pumpAndSettle();
    expect(c.hits, isNotEmpty);
    expect(editor.findStatus.value.total, greaterThan(0));
    editor.clearFind();
    await c.selectBetween(0, (x: 0, y: 0), 0, (x: 1000, y: 1000));
    expect(editor.isActionEnabled(_copy), isTrue);
    expect(editor.executeAction(_copy), isTrue);
    await tester.pumpAndSettle();
    expect(copied, ['page text']);
    c.clearSelection();

    // Editable again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(c.isReadOnly, isFalse);
    expect(c.readOnlyTooltip, isNull);
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(await c.formClick(0, 210, 310), isTrue);
    expect(agree.checked, isTrue);
    expect(await c.addNote(0, 50, 50, 'taken'), isNotNull);
    await tester.pumpAndSettle();
    expect(editor.isDirty.value, isTrue);
    expect(editor.isActionEnabled(_save), isTrue);
    expect(editor.isActionEnabled(_undo), isTrue);
    expectGreyed(tester, greyed: false);
    final ink = _under<IconButton>(
      tester,
      find.byKey(const ValueKey('pdf-tool-ink')),
    );
    expect(ink.onPressed, isNotNull);
    // The notices' toasts run out.
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('FPDF-RO-2: a grade starting with unsaved edits keeps them: '
      'the focused field\'s typing is committed, undo and redo are refused; '
      'once the grade ends undo works and a save writes them', (tester) async {
    final (w, a, agree) = formWorkspace();
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgePdfEditor;
    await w.show(tester, editor);
    final c = editor.controller;
    await c.addNote(0, 50, 50, 'kept');
    expect(await c.formClick(0, 210, 310), isTrue);
    await tester.pumpAndSettle();
    expect(editor.isDirty.value, isTrue);
    expect(agree.checked, isTrue);

    editor.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(c.isReadOnly, isTrue);
    expect(c.formFocus, isNull, reason: 'the field let go of the focus');
    expect(editor.isDirty.value, isTrue, reason: 'the edits stay');
    expect(editor.isActionEnabled(_undo), isFalse);
    expect(editor.isActionEnabled(_redo), isFalse);
    editor.executeAction(_undo);
    await tester.pumpAndSettle();
    expect(c.annotationsOn(0), hasLength(1), reason: 'undo refused');
    expect(agree.checked, isTrue);
    expect(editor.isActionEnabled(_save), isFalse);
    editor.executeAction(_save);
    await tester.pumpAndSettle();
    expect(
      String.fromCharCodes(w.files.read('/docs/a.pdf')!),
      '%PDF-/docs/a.pdf',
    );
    expectGreyed(tester, greyed: true);

    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.isActionEnabled(_undo), isTrue);
    editor.executeAction(_undo);
    await tester.pumpAndSettle();
    expect(agree.checked, isFalse, reason: 'the check box edit undone');
    editor.executeAction(_redo);
    await tester.pumpAndSettle();
    expect(saveOwnedEditor(editor), isTrue);
    await tester.pumpAndSettle();
    expect(String.fromCharCodes(w.files.read('/docs/a.pdf')!), '%PDF-saved');
    expect(editor.isDirty.value, isFalse);
    await tester.pump(const Duration(seconds: 30));
  });
}
