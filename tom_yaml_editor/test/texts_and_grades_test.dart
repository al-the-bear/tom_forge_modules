/// The YAML editor in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The editor is constructed under `tom_yaml_editor`'s scope, as Webwork
/// constructs it (Tom Forge's adapter below its own scope), and reads its
/// words from `lib/resources/tom_yaml_editor_en.json` there; its panes and
/// their buttons and menu entries are graded by the elements
/// `lib/resources/tom_yaml_editor_auth.json` declares. One test mounts the
/// package under a nested scope.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_yaml_editor/tom_yaml_editor.dart';

const _package = 'tom_yaml_editor';
const _yaml = 'name: demo\nempty:\nnested:\n  key: value\n  other: 2\n';

Future<YamlEditorController> _pump(
  WidgetTester tester, {
  String scope = _package,
}) async {
  final controller = YamlEditorController(initialYaml: _yaml);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          scope,
          () => YamlSchemaEditor(controller: controller),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Iterable<ActionButton> _buttons(WidgetTester tester, String tooltip) => tester
    .widgetList<ActionButton>(find.byType(ActionButton))
    .where((b) => b.tooltip == tooltip);

Future<void> _openMenu(WidgetTester tester, String row) async {
  await tester.tap(find.text(row), buttons: kSecondaryButton);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => kYamlEditorDebug = false);

  group('words', () {
    testWidgets(
        'the tool bar, the row buttons and the context menu read the '
        'package\'s texts', (tester) async {
      await _pump(tester);
      expect(find.text('Tree mode'), findsOneWidget);
      expect(find.byTooltip('Switch to text mode'), findsOneWidget);
      expect(_buttons(tester, 'Remove'), isNotEmpty);
      expect(_buttons(tester, 'Edit as YAML'), isNotEmpty);
      await _openMenu(tester, 'key:');
      for (final label in const [
        'Move up',
        'Move down',
        'Insert key above',
        'Insert key below',
        'Remove',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('text mode names itself and the way back', (tester) async {
      await _pump(tester);
      await tester.tap(find.byTooltip('Switch to text mode'));
      await tester.pumpAndSettle();
      expect(find.text('Text mode'), findsOneWidget);
      expect(find.byTooltip('Switch to tree mode'), findsOneWidget);
    });

    testWidgets('the problems pane reads the texts of the editor above it', (
      tester,
    ) async {
      // Mounted only under a host's scope, so the words can come from
      // nowhere else.
      PackageTexts.load(_package).install('host.tom_yaml_editor');
      final scope =
          runInScopePath('host.tom_yaml_editor', () => TomScope.current);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: YamlEditorTexts(
              texts: TomTexts(scope),
              child: const ValidationErrorList(errors: []),
            ),
          ),
        ),
      );
      expect(find.text('No validation errors'), findsOneWidget);
    });

    testWidgets(
        'a null value offers its conversions in the package\'s '
        'words', (tester) async {
      await _pump(tester);
      await tester.tap(find.byTooltip('Convert to type'));
      await tester.pumpAndSettle();
      for (final label in const ['String', 'Integer', 'Number', 'Boolean']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    test(
        'the actions and their descriptors take the words of the scope they '
        'are made in', () {
      runInScopePath(_package, () {
        expect(YamlEditorActions.addKey().label, 'Add Key');
        final toggle = YamlEditorActions.descriptors.single;
        expect(toggle.label, 'Toggle Text Mode');
        expect(toggle.category, 'YAML Editor');
      });
    });
  });

  group('grades', () {
    testWidgets('the editor graded none draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.yamlEditor': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.text('name:'), findsNothing);
        },
      );
    });

    testWidgets(
        'the editor graded read opens read-only: changing buttons '
        'are disabled with the not-permitted text, collapsing and the '
        'inspector stay', (tester) async {
      await withAuthGrades(
        {'$_package.editor.yamlEditor': TomAuthState.read},
        () async {
          await _pump(tester);
          expect(find.text('name:'), findsOneWidget);
          final locked = _buttons(tester, 'You may not change this').toList();
          expect(locked, isNotEmpty);
          expect(locked.every((b) => b.onPressed == null), isTrue);
          expect(
            _buttons(tester, 'Edit as YAML').every((b) => b.onPressed != null),
            isTrue,
          );
          await _openMenu(tester, 'nested:');
          expect(find.text('Collapse'), findsOneWidget);
        },
      );
    });

    testWidgets(
        'a row button graded none is not shown; disabled says it is '
        'not permitted', (tester) async {
      await withAuthGrades(
        {'$_package.rowActions.removeIconButton': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(_buttons(tester, 'Remove'), isEmpty);
          expect(_buttons(tester, 'Edit as YAML'), isNotEmpty);
        },
      );
      await withAuthGrades(
        {'$_package.rowActions.addKeyIconButton': TomAuthState.disabled},
        () async {
          await _pump(tester);
          expect(_buttons(tester, 'Add key'), isEmpty);
          final locked = _buttons(tester, 'You may not change this');
          expect(locked, isNotEmpty);
          expect(locked.every((b) => b.onPressed == null), isTrue);
        },
      );
    });

    testWidgets(
        'a context-menu entry graded none is left out; disabled is '
        'shown inactive', (tester) async {
      await withAuthGrades(
        {
          '$_package.mapMenu.removeMenuItem': TomAuthState.none,
          '$_package.mapMenu.moveUpMenuItem': TomAuthState.disabled,
        },
        () async {
          await _pump(tester);
          await _openMenu(tester, 'key:');
          expect(find.text('Remove'), findsNothing);
          final moveUp = tester.widget<PopupMenuItem<Object?>>(
            find.ancestor(
              of: find.text('Move up'),
              matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
            ),
          );
          expect(moveUp.enabled, isFalse);
          expect(find.text('Insert key above'), findsOneWidget);
        },
      );
    });

    testWidgets('the tool bar\'s mode switch graded none is not shown', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.toolbar.textModeIconButton': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.text('Tree mode'), findsOneWidget);
          expect(find.byTooltip('Switch to text mode'), findsNothing);
        },
      );
    });

    testWidgets('the null value\'s conversion graded none is not offered', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.convert.convertSelect': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.byTooltip('Convert to type'), findsNothing);
        },
      );
    });
  });

  testWidgets(
      'mounted under a nested scope, the editor reads its words '
      'there', (tester) async {
    PackageTexts.load(_package).install('host.tom_yaml_editor');
    await _pump(tester, scope: 'host.tom_yaml_editor');
    expect(find.text('Tree mode'), findsOneWidget);
    expect(find.byTooltip('Switch to text mode'), findsOneWidget);
    expect(_buttons(tester, 'Remove'), isNotEmpty);
  });
}
