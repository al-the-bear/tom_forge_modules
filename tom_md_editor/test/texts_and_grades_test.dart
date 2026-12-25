/// The Markdown editor in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The editor is constructed under `tom_md_editor`'s scope, as Tom Forge's
/// adapter constructs it below its own scope and Webwork at the root, and
/// reads its words from `lib/resources/tom_md_editor_en.json` there; its
/// tool bar, outline, preview and raw editor are graded by the elements
/// `lib/resources/tom_md_editor_auth.json` declares. One test mounts the
/// package under a nested scope.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_md_editor';
const _doc = '# Intro\n\nHello world.\n\n## Details\n\nMore text.\n';

Future<MdEditorController> _pump(
  WidgetTester tester, {
  String scope = _package,
  bool readOnly = false,
  String markdown = _doc,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = MdEditorController()..replaceContent(markdown);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          scope,
          () => MdEditor(
            controller: controller,
            readOnly: readOnly,
            settings: MdEditorSettings.standard().copyWith(
              showToolbar: true,
              autoHideEditor: false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// The raw editor shows the selected section.
Future<void> _selectFirst(WidgetTester tester, MdEditorController c) async {
  c.selectSection(c.document.sections.first);
  await tester.pumpAndSettle();
}

IconButton? _button(WidgetTester tester, String tooltip) {
  final found = find.ancestor(
    of: find.byTooltip(tooltip),
    matching: find.byType(IconButton),
  );
  return found.evaluate().isEmpty
      ? null
      : tester.widget<IconButton>(found.first);
}

void main() {
  group('words', () {
    testWidgets('the tool bar and the outline read the package\'s texts', (
      tester,
    ) async {
      await _pump(tester);
      for (final tooltip in const [
        'Undo',
        'Redo',
        'Bold',
        'Italic',
        'Search',
      ]) {
        expect(find.byTooltip(tooltip), findsWidgets, reason: tooltip);
      }
      expect(find.text('Document Outline'), findsOneWidget);
      expect(find.byTooltip('Collapse All'), findsOneWidget);
    });

    test('the actions take the words of the scope they are made in', () {
      runInScopePath(_package, () {
        expect(MdEditorActions.toggleBold().label, 'Bold');
        expect(MdEditorActions.search().label, 'Find');
      });
    });

    test('a refused line edit names its reason by id, resolved where it is '
        'shown', () {
      final result = mdApplyLineEdit(
        'a\nb\n',
        const MdLineEdit(
          startLine: 5,
          endLine: 6,
          expected: '',
          replacement: '',
        ),
      );
      final reason = (result as MdLineEditRefused).reason;
      expect(reason.key, 'lineEdit.outOfRangeMessage.text');
      final texts = runInScopePath(_package, () => TomTexts(TomScope.current));
      expect(
        texts.text(reason.key, params: reason.params),
        'Lines 6–6 are not in the file (3 lines). Reload the document.',
      );
      expect(MdLineEditRefused.markMissing('{++x++}').reason, isA<ForgeText>());
    });
  });

  group('grades', () {
    testWidgets('the editor graded none draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.mdEditor': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.text('Document Outline'), findsNothing);
          expect(find.byTooltip('Bold'), findsNothing);
        },
      );
    });

    testWidgets('the editor graded read opens read-only: editing buttons are '
        'disabled, collapsing the outline stays', (tester) async {
      await withAuthGrades(
        {'$_package.editor.mdEditor': TomAuthState.read},
        () async {
          await _pump(tester);
          expect(find.text('Document Outline'), findsOneWidget);
          expect(_button(tester, 'Bold')?.onPressed, isNull);
          final collapse = tester.widget<InkWell>(
            find
                .ancestor(
                  of: find.byTooltip('Collapse All'),
                  matching: find.byType(InkWell),
                )
                .first,
          );
          expect(collapse.onTap, isNotNull);
        },
      );
    });

    testWidgets('a tool bar button graded none is not shown; disabled is '
        'inactive', (tester) async {
      await withAuthGrades(
        {
          '$_package.toolbar.boldIconButton': TomAuthState.none,
          '$_package.toolbar.italicIconButton': TomAuthState.disabled,
        },
        () async {
          await _pump(tester);
          expect(find.byTooltip('Bold'), findsNothing);
          expect(find.byTooltip('Strikethrough'), findsWidgets);
          expect(_button(tester, 'Italic')?.onPressed, isNull);
        },
      );
    });

    testWidgets('the outline\'s buttons graded none are not shown', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.outline.collapseAllIconButton': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.byTooltip('Collapse All'), findsNothing);
          expect(find.byTooltip('Expand All'), findsOneWidget);
        },
      );
    });
  });

  group('panes', () {
    testWidgets('the raw editor names its header and grades its buttons', (
      tester,
    ) async {
      await _selectFirst(tester, await _pump(tester));
      expect(find.byTooltip('Show full document'), findsOneWidget);
      expect(find.byTooltip('Move to right'), findsOneWidget);
      await withAuthGrades(
        {'$_package.raw.showFullDocumentIconButton': TomAuthState.none},
        () async {
          await _selectFirst(tester, await _pump(tester));
          expect(find.byTooltip('Show full document'), findsNothing);
          expect(find.byTooltip('Move to right'), findsOneWidget);
        },
      );
    });

    testWidgets('the preview\'s task check box graded disabled does not '
        'toggle', (tester) async {
      const tasks = '# Tasks\n\n- [ ] open\n';
      await withAuthGrades(
        {'$_package.preview.taskCheckbox': TomAuthState.disabled},
        () async {
          final c = await _pump(tester, markdown: tasks);
          await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
          await tester.pumpAndSettle();
          expect(c.markdown, contains('- [ ] open'));
        },
      );
      final c = await _pump(tester, markdown: tasks);
      await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
      await tester.pumpAndSettle();
      expect(c.markdown, contains('- [x] open'));
    });
  });

  testWidgets('mounted under a nested scope, the editor reads its words '
      'there', (tester) async {
    PackageTexts.load(_package).install('host.tom_md_editor');
    await _pump(tester, scope: 'host.tom_md_editor');
    expect(find.text('Document Outline'), findsOneWidget);
    expect(find.byTooltip('Bold'), findsWidgets);
  });
}
