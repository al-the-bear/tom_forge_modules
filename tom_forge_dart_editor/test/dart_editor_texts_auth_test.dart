/// The Dart editor's texts and grades in the scope it is constructed in (the
/// workspace guidelines i18n.md section 7 and ui_authorization.md
/// section 3): the editor type and the editor read the package's words
/// there, and the settings page shows them; the editor and
/// the settings are graded there — one setting of grade none, one disabled
/// and one read.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart'
    show DartCodeController, DartEditorActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The scope an application mounts the package under.
const _scope = 'tom_forge_dart_editor';

const _panel = '$_scope.configuration.forgeEditorDartPanel';

void main() {
  test('the type and the editor read the package\'s words in '
      'the scope they were constructed in', () {
    final type = runInScopePath(_scope, forgeDartEditorType);
    expect(type.textScope.path, _scope);
    expect(type.labelText, 'Dart Code Editor');
    expect(type.descriptionText, 'Edit with Dart syntax highlighting');

    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    final editor =
        type.create(
              ForgeKitEditorRequest(
                uri: Uri.parse('untitled:main.dart'),
                content: 'void main() {}\n',
                module: bed.shellModule,
              ),
            )
            as ForgeDartEditor;
    addTearDown(editor.dispose);
    expect(editor.textScope, same(type.textScope));

    // An editor without a file is titled by the package's word for it.
    final untitled = runInScopePath(
      _scope,
      () => ForgeDartEditor(
        controller: DartCodeController(),
        module: bed.shellModule,
      ),
    );
    addTearDown(untitled.dispose);
    expect(untitled.title.value, 'Dart');
  });

  test('the Dart editor and its action descriptors are made below the '
      'adapter\'s scope, where Tom Forge\'s hosts mount it', () {
    final type = runInScopePath(_scope, forgeDartEditorType);
    expect(
      type.actionDescriptors.map((d) => d.label),
      containsAll(['Trigger Completion', 'Open Reference']),
    );
    expect(
      forgeDartEditorScoped(
        type.textScope,
        () => DartEditorActions.triggerCompletion().label,
      ),
      'Trigger Completion',
    );
    // Outside it, the editor's words are not mounted.
    expect(
      runInScopePath(_scope, () => DartEditorActions.triggerCompletion().label),
      isNot('Trigger Completion'),
    );
  });

  test('the editor is graded in the type\'s scope', () {
    final type = runInScopePath(_scope, forgeDartEditorType);
    final grade = withAuthGrades(const {
      '$_scope.editors.dartEditor': TomAuthState.read,
    }, () => type.textScope.auth(forgeEditorAuthId(type.id)));
    expect(grade, TomAuthState.read);
  });

  group('the settings page', () {
    Future<ForgeEditorSettingsTestBed> pump(WidgetTester tester) =>
        ForgeEditorSettingsTestBed.pump(tester, [
          runInScopePath(_scope, forgeDartEditorType),
        ]);

    testWidgets('shows the words of the package\'s resource file', (
      tester,
    ) async {
      await pump(tester);
      for (final text in const [
        'Dart Editor',
        'Toolbar',
        'Show toolbar',
        'Autocompletion',
        'Max items',
        'Diagnostics — Errors',
        'Diagnostics — Warnings',
        'Diagnostics — Info',
        'Toolbar Buttons',
        'Open reference',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.textContaining('configuration.'), findsNothing);
    });

    testWidgets('none hides a setting, disabled shows it without its value, '
        'read shows the value without editing', (tester) async {
      await withAuthGrades(
        const {
          '$_panel.showToolbarSwitch': TomAuthState.none,
          '$_panel.popupPreferBelowSwitch': TomAuthState.disabled,
          '$_panel.showOpenReferenceButtonSwitch': TomAuthState.read,
        },
        () async {
          final bed = await pump(tester);
          expect(find.text('Show toolbar'), findsNothing);

          expect(find.text('Popup below'), findsOneWidget);
          expect(bed.switchOf('popupPreferBelow'), findsNothing);

          final reference = bed.switchOf('showOpenReferenceButton');
          expect(reference, findsOneWidget);
          final setting = ForgeDartEditorConfiguration.description.settings
              .firstWhere((s) => s.id == 'showOpenReferenceButton');
          final before = bed.values.valueOf(setting);
          await tester.tap(reference, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(bed.values.valueOf(setting), before);
        },
      );
    });
  });
}
