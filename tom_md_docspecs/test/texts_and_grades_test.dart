/// The DocSpecs plugin in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The package's widgets are built inside the editor's texts
/// ([MdEditorTexts]) of the scope `tom_md_editor`, and read their words from
/// `lib/resources/tom_md_docspecs_en.json` mounted below it
/// (`tom_md_editor.tom_md_docspecs`, flutter_test_config.dart); their
/// buttons and fields are graded by the elements
/// `lib/resources/tom_md_docspecs_auth.json` declares. One test mounts the
/// package under a nested scope.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_doc_specs/tom_doc_specs.dart' as specs;
import 'package:tom_md_docspecs/tom_md_docspecs.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _graded = 'tom_md_editor.tom_md_docspecs';

/// A schema with one section type, written in SQL.
specs.DocSpecSchema _schema() => specs.DocSpecSchema(
  id: 'test',
  version: '1.0',
  sectionTypes: {
    'query': const specs.SectionTypeDef(
      name: 'query',
      prefix: 'Query',
      description: 'A query',
      format: 'sql',
    ),
  },
  document: specs.DocumentStructure(
    sections: {'query': const specs.SectionDef(sectionType: 'query')},
  ),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  String editorScope = 'tom_md_editor',
}) async {
  final scope = runInScopePath(editorScope, () => TomScope.current);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: MdEditorTexts(texts: TomTexts(scope), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _picker() =>
    MdSchemaPicker(schemas: [_schema()], theme: MdEditorTheme.light());

void main() {
  group('words', () {
    testWidgets('the info panel reads the package\'s texts', (tester) async {
      await _pump(
        tester,
        MdSchemaInfoPanel(schema: _schema(), theme: MdEditorTheme.light()),
      );
      expect(find.text('1 types'), findsOneWidget);
      await tester.tap(find.text('1 types'));
      await tester.pumpAndSettle();
      expect(find.text('Document Structure'), findsOneWidget);
      expect(find.text('Section Types (1)'), findsOneWidget);
    });

    testWidgets('the schema picker reads the package\'s texts', (tester) async {
      await _pump(tester, _picker());
      expect(find.text('Select Schema'), findsOneWidget);
      expect(find.text('Filter schemas...'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Select'), findsOneWidget);
      expect(find.text('Select a schema to preview'), findsOneWidget);
    });

    test('the support and its templates take the words below the editor', () {
      final support = MdDocSpecsSupport(_schema());
      expect(
        support.sectionTypeTooltip('query'),
        'query — A query — Format: sql',
      );
      expect(support.template('query'), '```sql\n// TODO: Add code here\n```');
    });
  });

  group('grades', () {
    testWidgets('a button graded none is not built', (tester) async {
      await withAuthGrades(
        {'$_graded.schemaPicker.cancelButton': TomAuthState.none},
        () async {
          await _pump(tester, _picker());
          expect(find.text('Cancel'), findsNothing);
          expect(find.text('Select'), findsOneWidget);
        },
      );
    });

    testWidgets('a button graded disabled cannot be used', (tester) async {
      await withAuthGrades(
        {'$_graded.schemaPicker.selectButton': TomAuthState.disabled},
        () async {
          await _pump(tester, _picker());
          await tester.tap(find.text('test'));
          await tester.pumpAndSettle();
          final select = tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Select'),
          );
          expect(select.onPressed, isNull);
          expect(
            find.ancestor(
              of: find.widgetWithText(FilledButton, 'Select'),
              matching: find.byType(Tooltip),
            ),
            findsOneWidget,
          );
          // The other button stays usable.
          final cancel = tester.widget<TextButton>(
            find.widgetWithText(TextButton, 'Cancel'),
          );
          expect(cancel.onPressed, isNotNull);
        },
      );
    });
  });

  group('nested scope', () {
    testWidgets('the words come from below the host\'s editor scope', (
      tester,
    ) async {
      // Mounted only under a host's editor scope, so the words can come
      // from nowhere else.
      installTexts(
        PackageTexts.load(
          'tom_md_docspecs',
        ).mountedAt('host.tom_md_editor.tom_md_docspecs'),
      );
      await _pump(tester, _picker(), editorScope: 'host.tom_md_editor');
      expect(find.text('Select Schema'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });
  });
}
