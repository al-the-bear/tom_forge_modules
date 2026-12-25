/// The module's and the editor's texts come from
/// lib/resources/tom_forge_pdf_pdfjs_en.json under the scope the module is
/// constructed in, and their elements are graded there: the editor under
/// Open With (none, disabled, read), the tab's mode actions, and the copy's
/// Show the main view.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_pdf_pdfjs/tom_forge_pdf_pdfjs.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/workspace.dart';

const _scope = 'tom_forge_pdf_pdfjs';
const _editor = '$_scope.editors.pdfPdfjsEditor';

void main() {
  testWidgets('FPDFJS-TEXT-1: the module name and the Open With choice are '
      'read from the package\'s texts under its scope', (tester) async {
    final w = Workspace();
    final a = w.add('/docs/a.pdf');
    expect(w.module.displayName, 'PDF view (pdf.js)');
    final choice = w.module.editorChoicesFor(a).single;
    expect(choice.label, 'pdf.js (web, comparison)');
    expect(choice.description, "Mozilla's pdf.js in a webview");
  });

  testWidgets('FPDFJS-AUTH-1: the pdf.js editor is graded under the '
      'module\'s scope (none, disabled, read)', (tester) async {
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
      expect(c.openable.single.id, ForgePdfJsModule.pdfJsChoiceId);
    });
  });

  testWidgets('FPDFJS-AUTH-2: the mode actions are graded by their titles '
      'under the module\'s scope', (tester) async {
    final w = Workspace();
    final js = w.openJs(w.add('/docs/a.pdf'));
    final actions = js.headerActions;
    expect(actions.map((action) => action.authPath), [
      'actions.componentsViewAction',
      'actions.integratedViewAction',
      'actions.fullViewAction',
    ]);
    await withAuthGrades(
      {
        '$_scope.actions.componentsViewAction': TomAuthState.none,
        '$_scope.actions.integratedViewAction': TomAuthState.disabled,
      },
      () async {
        expect(forgeActionListed(actions[0]), isFalse);
        expect(forgeActionListed(actions[1]), isTrue);
        expect(forgeActionPermitted(actions[1]), isFalse);
        expect(forgeActionPermitted(actions[2]), isTrue);
      },
    );
  });

  testWidgets('FPDFJS-AUTH-3: the copy\'s Show the main view is left out '
      'for none and inert for disabled and read', (tester) async {
    final w = Workspace();
    final js = w.openJs(w.add('/docs/a.pdf'));
    // Another editor is active, so a tap that showed the main view would
    // make the pdf.js editor active again.
    final other = w.openJs(w.add('/docs/b.pdf'));
    Future<void> showCopy() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: js.buildCopy)),
      ),
    );
    const button = '$_scope.split.showMainButton';

    await withAuthGrades({button: TomAuthState.none}, () async {
      await showCopy();
      expect(find.text('This view cannot be split.'), findsOneWidget);
      expect(find.text('Show the main view'), findsNothing);
    });
    for (final grade in [TomAuthState.disabled, TomAuthState.read]) {
      await withAuthGrades({button: grade}, () async {
        await showCopy();
        expect(w.api.state.activeEditor, same(other));
        expect(find.text('Show the main view'), findsOneWidget);
        await tester.tap(find.text('Show the main view'), warnIfMissed: false);
        expect(w.api.state.activeEditor, same(other), reason: '$grade');
      });
    }
  });
}
