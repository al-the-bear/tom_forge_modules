/// The pdf.js editor under the authorization grade `read`
/// (`ForgeEditor.authorizationReadOnly`): the page is loaded read-only and
/// told to refuse annotation and form edits, save, undo and redo are
/// refused, the tool bar's buttons that change the document are greyed out
/// with the not-permitted tooltip, finding and copying work, unsaved changes
/// stay; once the value is false the document is editable again.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_pdf_pdfjs/testing.dart' show FakePdfJsChannel;
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';

import 'support/workspace.dart';

// The component words its own not-permitted text
// (`common.notPermittedText.label` of its package); the adapter passes none.
const _componentTip = 'You may not change this';

const _save = StandardEditingActions.saveActionId;
const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;
const _copy = StandardEditingActions.copyActionId;

/// The tool bar's buttons that change the document (components mode).
const _editingButtons = [
  'pdfjs-tool-highlight',
  'pdfjs-tool-ink',
  'pdfjs-tool-freeText',
  'pdfjs-tool-stamp',
  'pdfjs-undo',
  'pdfjs-redo',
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

  /// The last `setReadOnly` the page was told, as `[on, tooltip]`.
  List<Object?>? lastReadOnly(FakePdfJsChannel page) =>
      page.calls.where((c) => c.$1 == 'setReadOnly').lastOrNull?.$2;

  testWidgets('FPDFJS-RO-1: opened with authorizationReadOnly true, the page '
      'is loaded read-only and refuses annotation and form edits, save is '
      'disabled and refused, the editing buttons are greyed out with the '
      'not-permitted tooltip, find and copy work; once the value is false '
      'it is editable again', (tester) async {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    final js = w.openJs(a);
    js.authorizationReadOnly.value = true;
    expect(js.setMode(TomPdfJsMode.components), isTrue);
    await w.show(tester, js);
    final page = w.pages.single;
    final c = js.controller;
    expect(c.state, TomPdfJsState.open);
    expect(c.isReadOnly, isTrue);
    expect(page.loads.last.queryParameters['readonly'], '1');
    expect(lastReadOnly(page), [true, _componentTip]);
    expect(page.readOnly, isTrue);
    expect(js.capabilities.isReadOnly, isTrue);
    expect(forgeEditorRefuses(js, _undo), isTrue);
    expect(forgeEditorRefuses(js, _copy), isFalse);

    // No annotation edit, no form edit.
    await c.setTool(TomPdfJsTool.ink);
    expect(c.tool, TomPdfJsTool.none);
    expect(page.callNames, isNot(contains('setTool')));
    expect(page.add('ink'), isFalse);
    expect(page.fill('Text1', 'refused'), isFalse);
    await tester.pumpAndSettle();
    expect(page.annotations, isEmpty);
    expect(page.fields, isEmpty);
    expect(js.isDirty.value, isFalse);

    // Save disabled and refused.
    expect(js.isActionEnabled(_save), isFalse);
    js.executeAction(_save);
    await tester.pumpAndSettle();
    expect(page.callNames, isNot(contains('save')));
    expect(
      String.fromCharCodes(w.files.read('/docs/a.pdf')!),
      '%PDF-/docs/a.pdf',
    );
    expectGreyed(tester, greyed: true);

    // Find reaches the page; copying is the page's own and not refused.
    js.find('text');
    await tester.pumpAndSettle();
    expect(page.calls.last.$1, 'find');
    expect(page.calls.last.$2.first, 'text');
    js.clearFind();

    // Editable again: the page loaded read-only (pdf.js's annotation
    // editor off) is loaded anew.
    final loads = page.loads.length;
    js.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(c.isReadOnly, isFalse);
    expect(js.capabilities.isReadOnly, isFalse);
    expect(page.loads.length, loads + 1);
    expect(page.loads.last.queryParameters['readonly'], '0');
    expect(c.state, TomPdfJsState.open);
    expect(page.readOnly, isFalse);
    expect(page.add('ink'), isTrue);
    expect(page.fill('Text1', 'taken'), isTrue);
    await tester.pumpAndSettle();
    expect(js.isDirty.value, isTrue);
    expect(js.isActionEnabled(_save), isTrue);
    expect(js.isActionEnabled(_undo), isTrue);
    expectGreyed(tester, greyed: false);
    final ink = _under<IconButton>(
      tester,
      find.byKey(const ValueKey('pdfjs-tool-ink')),
    );
    expect(ink.onPressed, isNotNull);
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('FPDFJS-RO-2: a grade starting with unsaved changes keeps '
      'them in the page (no reload), undo and redo are refused; once the '
      'grade ends the page takes edits again without a reload and undo '
      'works', (tester) async {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    final js = w.openJs(a);
    await w.show(tester, js);
    final page = w.pages.single;
    final c = js.controller;
    page.add('kept');
    await tester.pumpAndSettle();
    expect(js.isDirty.value, isTrue);
    final loads = page.loads.length;

    js.authorizationReadOnly.value = true;
    await tester.pumpAndSettle();
    expect(c.isReadOnly, isTrue);
    expect(page.loads.length, loads, reason: 'the changes stay in the page');
    expect(lastReadOnly(page), [true, _componentTip]);
    expect(js.isDirty.value, isTrue);
    expect(js.isActionEnabled(_undo), isFalse);
    expect(js.isActionEnabled(_redo), isFalse);
    js.executeAction(_undo);
    await tester.pumpAndSettle();
    expect(page.annotations, ['kept'], reason: 'undo refused');
    expect(page.add('refused'), isFalse);
    expect(js.isActionEnabled(_save), isFalse);

    js.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(page.loads.length, loads, reason: 'no reload: the editor is on');
    expect(lastReadOnly(page), [false, null]);
    expect(js.isActionEnabled(_undo), isTrue);
    js.executeAction(_undo);
    await tester.pumpAndSettle();
    expect(page.annotations, isEmpty);
    expect(js.isDirty.value, isFalse);
    await tester.pump(const Duration(seconds: 30));
  });
}
