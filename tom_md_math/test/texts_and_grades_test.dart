/// The math plugin in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The plugin reads its words under its own package's scope below the
/// editor's (`<editor scope>.tom_md_math`), as `MdEditorTexts.forPackage`
/// resolves it; its edit button and the overlay's Save are graded by the
/// elements `lib/resources/tom_md_math_auth.json` declares. One test mounts
/// the editor and the plugin under a nested scope.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_md_math/tom_md_math.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _editor = 'tom_md_editor';
const _plugin = '$_editor.tom_md_math';

const _doc = r'''# Math

$$
E = mc^2
$$
''';

/// The preview below the editor's texts at [editorScope], hovered over the
/// formula.
Future<void> _pumpAndHover(
  WidgetTester tester, {
  String editorScope = _editor,
}) async {
  final controller = MdEditorController()..replaceContent(_doc);
  addTearDown(controller.dispose);
  final scope = runInScopePath(editorScope, () => TomScope.current);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: MdEditorTexts(
          texts: TomTexts(scope),
          child: MdPreviewPanel(
            controller: controller,
            theme: MdEditorTheme.light(),
            settings: MdEditorSettings.standard(),
            plugins: [mdMathPlugin()],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(find.byType(Math).first));
  await tester.pumpAndSettle();
}

Future<void> _openOverlay(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          _editor,
          () => MdEditorTexts(
            texts: TomTexts(TomScope.current),
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => MdMathOverlay.show(
                  context: context,
                  theme: MdEditorTheme.light(),
                  isBlock: true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('words', () {
    testWidgets('the edit button names itself from the plugin\'s file', (
      tester,
    ) async {
      await _pumpAndHover(tester);
      expect(find.byTooltip('Edit math'), findsOneWidget);
    });

    testWidgets('the overlay reads its title, hint, placeholder and buttons', (
      tester,
    ) async {
      await _openOverlay(tester);
      expect(find.text('Edit Block Math'), findsOneWidget);
      expect(find.text('Enter LaTeX expression...'), findsOneWidget);
      expect(find.text('Preview will appear here...'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    test('the plugin\'s name is read under the texts it is given', () {
      final texts = runInScopePath(_plugin, () => TomTexts(TomScope.current));
      expect(mdMathPlugin().displayName(texts), 'Math (LaTeX)');
      expect(mdMathPlugin().textPackage, 'tom_md_math');
    });
  });

  group('grades', () {
    testWidgets('the edit button graded none is not drawn', (tester) async {
      await withAuthGrades(
        {'$_plugin.plugin.editIconButton': TomAuthState.none},
        () async {
          await _pumpAndHover(tester);
          expect(find.byTooltip('Edit math'), findsNothing);
          expect(find.byIcon(Icons.edit), findsNothing);
        },
      );
    });

    testWidgets('the edit button graded disabled says it is not permitted', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_plugin.plugin.editIconButton': TomAuthState.disabled},
        () async {
          await _pumpAndHover(tester);
          expect(find.byTooltip('Edit math'), findsNothing);
          expect(find.byTooltip('You may not change this'), findsOneWidget);
        },
      );
    });

    testWidgets('Save graded none is not offered; Cancel stays', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_plugin.overlay.saveButton': TomAuthState.none},
        () async {
          await _openOverlay(tester);
          expect(find.text('Save'), findsNothing);
          expect(find.text('Cancel'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('mounted under a nested scope, the plugin reads its words '
      'there', (tester) async {
    PackageTexts.load(
      _editor,
      packageRoot: '../tom_md_editor',
    ).install('host.tom_md_editor');
    PackageTexts.load('tom_md_math').install('host.tom_md_editor.tom_md_math');
    await _pumpAndHover(tester, editorScope: 'host.tom_md_editor');
    expect(find.byTooltip('Edit math'), findsOneWidget);
  });
}
