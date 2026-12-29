/// webwork 07_woneb25 — the sheet editor over a single-section spreadsheet
/// document.
///
/// - SS-1: the kind is offered for the spreadsheet body type and graded as
///   `editors.sheetDocumentEditor`; the editor shows the section's sheet,
///   Save writes the body into the container
///   and marks it clean, and the editor answers no text content.
/// - SS-2: read-only, Save is refused.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_formula/tom_formula.dart';

final _uri = Uri.file('/w/stock.webwork.zip');

Future<ForgeSectionDocument> _document(TomFileSystem fs) async {
  final doc = TomSingleSectionDocument.create(
    rootId: 'root',
    sectionId: 'sheet',
    title: 'Stock',
    bodyType: TomDocumentBodyTypes.spreadsheet,
    body: {
      'columns': [
        {'key': 'A'},
      ],
      'cells': {
        'A1': {'value': 'Item'},
      },
    },
  );
  await fs.write(
    _uri,
    await const TomBundleDocumentFormat().writeZip(null, doc.parts),
  );
  return (await ForgeSectionDocument.open(fs, _uri))!;
}

ForgeSheetEditor _editor(ForgeSectionDocument document) {
  final kind = forgeInScope('tom_forge_sheet_editor', forgeSheetSectionKind);
  return kind.create(
    ForgeSectionEditorRequest(
      document: document,
      module: ForgeTestModule(),
      save: (body, {children}) async {
        await document.save(body, children: children);
        return true;
      },
    ),
  ) as ForgeSheetEditor;
}

void main() {
  test('SS-1: the kind, an edit, Save [1229]', () async {
    final kind = forgeInScope('tom_forge_sheet_editor', forgeSheetSectionKind);
    expect(kind.bodyType, TomDocumentBodyTypes.spreadsheet);
    expect(forgeEditorAuthId(kind.id), 'editors.sheetDocumentEditor');
    expect(kind.labelText, 'Sheet Editor (document)');

    final fs = TomMemoryFileSystem();
    final document = await _document(fs);
    final editor = _editor(document);
    expect(editor.isSectionDocument, isTrue);
    expect(editor.getContent(), isNull);
    expect(editor.replaceContent('a,b'), isFalse);
    expect(editor.sheet.cells[CellAddress.parse('A1')]!.value, 'Item');

    // Written into the sheet the grid edits in place.
    editor.sheet.write({CellAddress.parse('A2'): const FormulaCell.value(3)});
    expect(editor.isActionEnabled(StandardEditingActions.saveActionId), isTrue);
    expect(editor.executeAction(StandardEditingActions.saveActionId), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final stored = (await ForgeSectionDocument.open(fs, _uri))!;
    expect(((stored.body! as Map)['cells'] as Map)['A2'], {'value': 3});
  });

  test('SS-2: read-only refuses Save [1229]', () async {
    final editor = _editor(await _document(TomMemoryFileSystem()))
      ..authorizationReadOnly.value = true;
    expect(editor.executeAction(StandardEditingActions.saveActionId), isFalse);
    expect(editor.capabilities.isReadOnly, isTrue);
  });
}
