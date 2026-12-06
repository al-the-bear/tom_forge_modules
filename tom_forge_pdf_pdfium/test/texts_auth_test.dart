/// The module's texts come from lib/resources/tom_forge_pdf_pdfium_en.json
/// under the scope it is constructed in, and its editor is graded there:
/// `none` withholds it from Open With, `disabled` lists it inactive, `read`
/// opens it read-only.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_pdf_pdfium/tom_forge_pdf_pdfium.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/workspace.dart';

const _scope = 'tom_forge_pdf_pdfium';
const _editor = '$_scope.editors.pdfPdfiumEditor';

void main() {
  testWidgets('FPDF-TEXT-1: the module name and the Open With choice are '
      'read from the package\'s texts under its scope', (tester) async {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    expect(w.module.displayName, 'PDF editor (PDFium)');
    final choice = w.module.editorChoicesFor(a).single;
    expect(choice.label, 'PDF editor (PDFium)');
    expect(choice.description, 'Native rendering, annotations and forms');
  });

  testWidgets('FPDF-AUTH-1: the PDFium editor is graded under the module\'s '
      'scope (none, disabled, read)', (tester) async {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    Future<ForgeEditorChoices> choices() =>
        w.api.editorPicker.choicesFor(ForgeContentItem(a));

    await withAuthGrades({_editor: TomAuthState.none}, () async {
      final c = await choices();
      expect(c.choices, isEmpty);
      expect(c.withheld, 1);
    });
    await withAuthGrades({_editor: TomAuthState.disabled}, () async {
      final c = await choices();
      expect(c.gradeOf(c.choices.single), TomAuthState.disabled);
      expect(c.openable, isEmpty);
    });
    await withAuthGrades({_editor: TomAuthState.read}, () async {
      final c = await choices();
      expect(c.gradeOf(c.choices.single), TomAuthState.read);
      expect(c.openable.single.id, ForgePdfiumModule.pdfiumChoiceId);
    });
  });
}
