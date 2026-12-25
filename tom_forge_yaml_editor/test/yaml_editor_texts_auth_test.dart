/// The YAML editor's texts and grades in the scope it is constructed in (the
/// workspace guidelines i18n.md section 7 and ui_authorization.md
/// section 3): the editor type, the file kind and the editor read the
/// package's words there, and the settings page shows them; the editor and
/// the settings are graded there — one setting of grade none, one disabled
/// and one read.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_yaml_editor/tom_yaml_editor.dart'
    show YamlEditorController, kYamlEditorDebug;

/// The scope an application mounts the package under.
const _scope = 'tom_forge_yaml_editor';

const _panel = '$_scope.configuration.forgeEditorYamlPanel';

void main() {
  setUp(() => kYamlEditorDebug = false);

  test('the type, the file kind and the editor read the package\'s words in '
      'the scope they were constructed in', () {
    final type = runInScopePath(_scope, forgeYamlEditorType);
    expect(type.textScope.path, _scope);
    expect(type.labelText, 'YAML Editor');
    expect(type.descriptionText, 'Edit with YAML structure view');
    expect(runInScopePath(_scope, forgeYamlFileKind).labelText, 'YAML Editor');

    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    final editor =
        type.create(
              ForgeKitEditorRequest(
                uri: Uri.parse('untitled:yaml'),
                content: 'a: 1\n',
                module: bed.shellModule,
              ),
            )
            as ForgeYamlEditor;
    addTearDown(editor.dispose);
    expect(editor.textScope, same(type.textScope));
    expect(editor.schemaLabel, 'YAML Schema Editor');

    // An editor without a file is titled by the package's word for it.
    final untitled = runInScopePath(
      _scope,
      () => ForgeYamlEditor(
        controller: YamlEditorController(),
        module: bed.shellModule,
      ),
    );
    addTearDown(untitled.dispose);
    expect(untitled.title.value, 'YAML');
  });

  testWidgets('the editor the adapter builds reads tom_yaml_editor\'s '
      'words below the adapter\'s scope', (tester) async {
    final type = runInScopePath(_scope, forgeYamlEditorType);
    expect(
      type.actionDescriptors.map((d) => d.label),
      contains('Toggle Text Mode'),
      reason:
          'tom_yaml_editor.actions.toggleTextModeAction, read at '
          '$_scope.tom_yaml_editor',
    );
    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    final editor =
        type.create(
              ForgeKitEditorRequest(
                uri: Uri.parse('untitled:yaml'),
                content: 'a: 1\n',
                module: bed.shellModule,
              ),
            )
            as ForgeYamlEditor;
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tree mode'), findsOneWidget);
    expect(find.byTooltip('Switch to text mode'), findsOneWidget);
  });

  test('the editor is graded in the type\'s scope', () {
    final type = runInScopePath(_scope, forgeYamlEditorType);
    final grade = withAuthGrades(const {
      '$_scope.editors.yamlEditor': TomAuthState.read,
    }, () => type.textScope.auth(forgeEditorAuthId(type.id)));
    expect(grade, TomAuthState.read);
  });

  group('the settings page', () {
    Future<ForgeEditorSettingsTestBed> pump(WidgetTester tester) =>
        ForgeEditorSettingsTestBed.pump(tester, [
          runInScopePath(_scope, forgeYamlEditorType),
        ]);

    testWidgets('shows the words of the package\'s resource file', (
      tester,
    ) async {
      await pump(tester);
      for (final text in const [
        'YAML Editor',
        'Tree & Structure',
        'Tree lines',
        'Inline validation',
        'Schema',
        'JSON Schema directory',
        'Layout',
        'Indent',
        'Preview lines',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.textContaining('configuration.'), findsNothing);
    });

    testWidgets('none hides a setting, disabled shows it without its value, '
        'read shows the value without editing', (tester) async {
      await withAuthGrades(
        const {
          '$_panel.showTreeLinesSwitch': TomAuthState.none,
          '$_panel.showAddButtonsSwitch': TomAuthState.disabled,
          '$_panel.showRemoveButtonsSwitch': TomAuthState.read,
        },
        () async {
          final bed = await pump(tester);
          expect(find.text('Tree lines'), findsNothing);

          expect(find.text('Add buttons'), findsOneWidget);
          expect(bed.switchOf('showAddButtons'), findsNothing);

          final remove = bed.switchOf('showRemoveButtons');
          expect(remove, findsOneWidget);
          final setting = ForgeYamlEditorConfiguration.description.settings
              .firstWhere((s) => s.id == 'showRemoveButtons');
          final before = bed.values.valueOf(setting);
          await tester.tap(remove, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(bed.values.valueOf(setting), before);
        },
      );
    });
  });
}
