/// The module's and the editor's texts come from
/// lib/resources/tom_forge_office_zetaoffice_en.json under the scope the
/// module is constructed in, and their elements are graded there: the
/// editor under Open With (none, disabled, read) and the copy's Show the
/// document.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_office_zetaoffice/tom_forge_office_zetaoffice.dart';
import 'package:tom_forge_office_zetaoffice_testing/tom_forge_office_zetaoffice_testing.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _scope = 'tom_forge_office_zetaoffice';
const _editor = '$_scope.editors.officeZetaofficeEditor';

void main() {
  testWidgets('FZO-TEXT-1: the module name, the Open With choice and the '
      'other route\'s button label are read from the package\'s texts under '
      'its scope', (tester) async {
    final w = ForgeZetaOfficeWorkspace();
    final a = await w.add('/docs/a.docx');
    expect(w.module.displayName, 'Office editor (ZetaOffice)');
    final choice = w.module.editorChoicesFor(a).single;
    expect(choice.label, 'ZetaOffice (web, comparison)');
    expect(
      choice.description,
      'LibreOffice compiled to WebAssembly, in a webview',
    );
    expect(w.module.openLabel, 'Open with ZetaOffice');
    expect(w.module.openGrade, TomAuthState.full);
    await w.close(tester);
  });

  testWidgets('FZO-AUTH-1: the ZetaOffice editor is graded under the '
      'module\'s scope (none, disabled, read)', (tester) async {
    final w = ForgeZetaOfficeWorkspace();
    final a = await w.add('/docs/a.docx');
    Future<ForgeEditorChoices> choices() =>
        w.shell.editorPicker.choicesFor(ForgeContentItem(a));

    await withAuthGrades({_editor: TomAuthState.none}, () async {
      final c = await choices();
      expect(c.choices.map((choice) => choice.id), isNot(contains(_choice)));
      expect(c.withheld, 1);
    });
    await withAuthGrades({_editor: TomAuthState.disabled}, () async {
      final c = await choices();
      final zeta = c.choices.singleWhere((choice) => choice.id == _choice);
      expect(c.gradeOf(zeta), TomAuthState.disabled);
      expect(c.openable.map((choice) => choice.id), isNot(contains(_choice)));
    });
    await withAuthGrades({_editor: TomAuthState.read}, () async {
      final c = await choices();
      final zeta = c.choices.singleWhere((choice) => choice.id == _choice);
      expect(c.gradeOf(zeta), TomAuthState.read);
      expect(c.openable.map((choice) => choice.id), contains(_choice));
    });
    await w.close(tester);
  });

  testWidgets('FZO-AUTH-2: the copy\'s Show the document is left out for '
      'none and inert for disabled and read; the other route\'s button '
      'answers its grade', (tester) async {
    final w = ForgeZetaOfficeWorkspace();
    final a = await w.add('/docs/a.docx');
    final b = await w.add('/docs/b.docx');
    w.module.open(a);
    final zeta = w.editorOf(a)! as ForgeZetaOfficeEditor;
    // Another editor is active, so a tap that showed the document would
    // make the first editor active again.
    w.module.open(b);
    final other = w.editorOf(b)!;
    await tester.pump();
    Future<void> showCopy() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: zeta.buildCopy)),
      ),
    );
    const button = '$_scope.split.showDocumentButton';

    await withAuthGrades({button: TomAuthState.none}, () async {
      await showCopy();
      expect(find.text('This view cannot be split.'), findsOneWidget);
      expect(find.text('Show the document'), findsNothing);
    });
    for (final grade in [TomAuthState.disabled, TomAuthState.read]) {
      await withAuthGrades({button: grade}, () async {
        await showCopy();
        expect(w.shell.state.activeEditor, same(other));
        expect(find.text('Show the document'), findsOneWidget);
        await tester.tap(find.text('Show the document'), warnIfMissed: false);
        await tester.pump();
        expect(w.shell.state.activeEditor, same(other), reason: '$grade');
      });
    }
    await withAuthGrades({
      '$_scope.routes.openWithZetaOfficeButton': TomAuthState.disabled,
    }, () async => expect(w.module.openGrade, TomAuthState.disabled));
    await tester.pumpWidget(const SizedBox());
    await w.close(tester);
  });
}

const _choice = ForgeZetaOfficeModule.choiceId;
