/// The module's, the editor's, the host's and the installer's texts come
/// from lib/resources/tom_forge_office_lok_en.json under the scope the
/// module is constructed in, and their elements are graded there: the
/// editor under Open With (none, disabled, read), the missing-LibreOffice
/// panel's buttons, the install help's install buttons and the two pickers.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_forge_office_lok_testing/tom_forge_office_lok_testing.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _scope = 'tom_forge_office_lok';
const _editor = '$_scope.editors.officeLokEditor';
const _choose = '$_scope.missingLibreOffice.chooseLibreOfficeButton';
const _alternative = '$_scope.missingLibreOffice.openAlternativeButton';
// The install help grades its install buttons itself, under its own package.
const _install = 'tom_tool_installer_ui.installHelp.installButton';
const _missing = LibreOfficeInstallation(state: LibreOfficeState.missing);

/// A route standing in for ZetaOffice, graded by [grade].
ForgeOfficeAlternativeRoute _route(
  List<Uri> opened, {
  TomAuthState Function()? grade,
}) => ForgeOfficeAlternativeRoute(
  choiceId: 'office.zetaoffice',
  label: () => 'Open with ZetaOffice',
  grade: grade,
  open: opened.add,
);

/// The workspace without LibreOffice, [a] open in the missing-LibreOffice
/// panel.
Future<(ForgeOfficeLokWorkspace, Uri)> _panel(
  WidgetTester tester, {
  ForgeOfficeAlternativeRoute Function(ForgeOfficeLokWorkspace)? alternative,
}) async {
  final w = ForgeOfficeLokWorkspace(
    installation: _missing,
    alternative: alternative,
  );
  final a = await w.add('/docs/a.docx');
  await w.module.detection;
  w.module.openUri(a);
  await w.show(tester, w.editorOf(a)!);
  return (w, a);
}

void main() {
  testWidgets('FOFF-TEXT-1: the module name and the Open With choice (its '
      'title naming the kind\'s LibreOffice application) are read from the '
      'package\'s texts under its scope', (tester) async {
    final w = ForgeOfficeLokWorkspace();
    final a = await w.add('/docs/a.docx');
    final b = await w.add('/docs/b.xlsx');
    await w.module.detection;
    expect(w.module.displayName, 'Office editor (LibreOfficeKit)');
    final choice = w.module.editorChoicesFor(a).single;
    expect(choice.label, 'LibreOffice Writer (native)');
    expect(
      choice.description,
      'The installed LibreOffice through LibreOfficeKit',
    );
    expect(
      w.module.editorChoicesFor(b).single.label,
      'LibreOffice Calc (native)',
    );
    await w.close(tester);
  });

  testWidgets('FOFF-AUTH-1: the LibreOfficeKit editor is graded under the '
      'module\'s scope (none, disabled, read)', (tester) async {
    final w = ForgeOfficeLokWorkspace();
    final a = await w.add('/docs/a.docx');
    await w.module.detection;
    Future<ForgeEditorChoices> choices() =>
        w.shell.editorPicker.choicesFor(ForgeContentItem(a));
    const lok = ForgeOfficeLokModule.lokChoiceId;

    await withAuthGrades({_editor: TomAuthState.none}, () async {
      final c = await choices();
      expect(c.choices.map((choice) => choice.id), isNot(contains(lok)));
      expect(c.withheld, 1);
    });
    await withAuthGrades({_editor: TomAuthState.disabled}, () async {
      final c = await choices();
      final choice = c.choices.singleWhere((choice) => choice.id == lok);
      expect(c.gradeOf(choice), TomAuthState.disabled);
      expect(c.openable.map((choice) => choice.id), isNot(contains(lok)));
    });
    await withAuthGrades({_editor: TomAuthState.read}, () async {
      final c = await choices();
      final choice = c.choices.singleWhere((choice) => choice.id == lok);
      expect(c.gradeOf(choice), TomAuthState.read);
      expect(c.openable.map((choice) => choice.id), contains(lok));
    });
    await w.close(tester);
  });

  testWidgets('FOFF-AUTH-2: the panel\'s Choose LibreOffice… is left out for '
      'none and inert for disabled; the install buttons, graded by the help '
      'itself, are inert unless the user may install', (tester) async {
    await withAuthGrades({_choose: TomAuthState.none}, () async {
      final (w, _) = await _panel(tester);
      expect(find.text('Choose LibreOffice…'), findsNothing);
      await w.close(tester);
    });
    await withAuthGrades(
      {_choose: TomAuthState.disabled, _install: TomAuthState.disabled},
      () async {
        final (w, _) = await _panel(tester);
        w.picked = '/Applications/LibreOffice.app';
        final choose = find.text('Choose LibreOffice…');
        expect(choose, findsOneWidget);
        await tester.ensureVisible(choose);
        await tester.tap(choose, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(w.userPath, isNull, reason: 'the inert button chose nothing');

        final install = find.byKey(
          const ValueKey('tool-install-run-macos-brew-cask'),
        );
        await tester.ensureVisible(install);
        await tester.tap(install, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('tool-install-confirm-dialog')),
          findsNothing,
          reason: 'the install button is inactive',
        );
        await w.close(tester);
      },
    );
  });

  testWidgets('FOFF-AUTH-3: the other route\'s button answers the route\'s '
      'grade when it gives one, else the panel\'s own (read: shown, '
      'inert)', (tester) async {
    final opened = <Uri>[];
    await withAuthGrades({_alternative: TomAuthState.full}, () async {
      final (w, _) = await _panel(
        tester,
        alternative: (_) => _route(opened, grade: () => TomAuthState.none),
      );
      expect(find.text('Open with ZetaOffice'), findsNothing);
      await w.close(tester);
    });
    await withAuthGrades({_alternative: TomAuthState.read}, () async {
      final (w, _) = await _panel(tester, alternative: (_) => _route(opened));
      final button = find.text('Open with ZetaOffice');
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.tap(button, warnIfMissed: false);
      await tester.pump();
      expect(opened, isEmpty);
      await w.close(tester);
    });
  });

  testWidgets('FOFF-AUTH-4: the pickers open only for a user who may change '
      'what they pick (read: nothing is picked)', (tester) async {
    final w = ForgeOfficeLokWorkspace();
    await w.module.detection;
    w.picked = '/Applications/LibreOffice.app';
    final host = forgeInScope(
      _scope,
      () => ForgeOfficeHost(
        filePath: '/docs/a.docx',
        api: w.shell,
        files: w.files,
        launcher: () => throw UnimplementedError('never started'),
        pickImage: () async => '/pictures/a.png',
      ),
    );
    await withAuthGrades(
      {
        '$_scope.detection.chooseLibreOfficeDialog': TomAuthState.read,
        '$_scope.images.insertImageDialog': TomAuthState.read,
      },
      () async {
        await w.module.chooseLibreOffice();
        expect(w.userPath, isNull);
        expect(await host.pickImage(), isNull);
      },
    );
    expect(await host.pickImage(), '/pictures/a.png');
    await w.module.chooseLibreOffice();
    expect(w.userPath, '/Applications/LibreOffice.app');
    await w.close(tester);
  });
}
