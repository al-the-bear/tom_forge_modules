/// The Markdown editor's texts and grades in the scope it is constructed in (the
/// workspace guidelines i18n.md section 7 and ui_authorization.md
/// section 3): the editor type, the file kind and the editor read the
/// package's words there, and the settings page shows them; the editor and
/// the settings are graded there — one setting of grade none, one disabled
/// and one read.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_ui_testing/tom_forge_ui_testing.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_md_editor/tom_md_editor.dart'
    show MdEditorActions, MdEditorController;
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The scope an application mounts the package under.
const _scope = 'tom_forge_md_editor';

const _panel = '$_scope.configuration.forgeEditorMdPanel';

void main() {
  test('the type, the file kind and the editor read the package\'s words in '
      'the scope they were constructed in', () {
    final type = runInScopePath(_scope, forgeMarkdownEditorType);
    expect(type.textScope.path, _scope);
    expect(type.labelText, 'Markdown Editor');
    expect(type.descriptionText, 'Edit with rich markdown preview');
    expect(
      runInScopePath(_scope, forgeMarkdownFileKind).labelText,
      'Markdown Editor',
    );

    final bed = ForgeFileKindTestBed();
    addTearDown(bed.dispose);
    final editor =
        type.create(
              ForgeKitEditorRequest(
                uri: Uri.parse('untitled:notes.md'),
                content: '# A\n',
                module: bed.shellModule,
              ),
            )
            as ForgeMdEditor;
    addTearDown(editor.dispose);
    expect(editor.textScope, same(type.textScope));

    // An editor without a file is titled by the package's word for it.
    final untitled = runInScopePath(
      _scope,
      () => ForgeMdEditor(
        controller: MdEditorController(),
        module: bed.shellModule,
      ),
    );
    addTearDown(untitled.dispose);
    expect(untitled.title.value, 'Markdown');
  });

  test('the Markdown editor is constructed below the adapter\'s scope, '
      'where Tom Forge\'s hosts mount it', () {
    final type = runInScopePath(_scope, forgeMarkdownEditorType);
    // An action made there reads tom_md_editor's word.
    expect(
      forgeMdEditorScoped(
        type.textScope,
        () => MdEditorActions.toggleBold().label,
      ),
      'Bold',
    );
    // Outside it, the editor's words are not mounted.
    expect(
      runInScopePath(_scope, () => MdEditorActions.toggleBold().label),
      isNot('Bold'),
    );
  });

  test('the editor is graded in the type\'s scope', () {
    final type = runInScopePath(_scope, forgeMarkdownEditorType);
    final grade = withAuthGrades(const {
      '$_scope.editors.mdEditor': TomAuthState.read,
    }, () => type.textScope.auth(forgeEditorAuthId(type.id)));
    expect(grade, TomAuthState.read);
  });

  group('the settings page', () {
    Future<ForgeEditorSettingsTestBed> pump(WidgetTester tester) =>
        ForgeEditorSettingsTestBed.pump(tester, [
          runInScopePath(_scope, forgeMarkdownEditorType),
        ]);

    testWidgets('shows the words of the package\'s resource file', (
      tester,
    ) async {
      await pump(tester);
      for (final text in const [
        'Markdown Editor',
        'Layout',
        'Show tree',
        'Raw Editor',
        'Main Panel',
        'Markdown Features',
        'Math (KaTeX)',
        'Code Blocks',
        'Behavior',
        'Schema',
        'DocSpec schema directory',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.textContaining('configuration.'), findsNothing);
    });

    testWidgets('none hides a setting, disabled shows it without its value, '
        'read shows the value without editing', (tester) async {
      await withAuthGrades(
        const {
          '$_panel.showTreeSwitch': TomAuthState.none,
          '$_panel.showStatusBarSwitch': TomAuthState.disabled,
          '$_panel.showSearchBoxSwitch': TomAuthState.read,
        },
        () async {
          final bed = await pump(tester);
          expect(find.text('Show tree'), findsNothing);

          expect(find.text('Show status bar'), findsOneWidget);
          expect(bed.switchOf('showStatusBar'), findsNothing);

          final searchBox = bed.switchOf('showSearchBox');
          expect(searchBox, findsOneWidget);
          final setting = ForgeMarkdownEditorConfiguration.description.settings
              .firstWhere((s) => s.id == 'showSearchBox');
          final before = bed.values.valueOf(setting);
          await tester.tap(searchBox, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(bed.values.valueOf(setting), before);
        },
      );
    });
  });
}
