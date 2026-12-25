/// The reading notation in the Markdown preview: `MdPreviewPanel` with the
/// [MdNotationPlugin] shows each kind in its mode.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_docspecs/tom_md_docspecs.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

Future<void> _pump(
  WidgetTester tester,
  String source, {
  NotationReadingModes modes = const NotationReadingModes(),
}) async {
  final controller = MdEditorController()..replaceContent(source);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MdPreviewPanel(
          controller: controller,
          theme: MdEditorTheme.light(),
          settings: MdEditorSettings.standard(),
          plugins: [MdNotationPlugin(modes: modes)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Finder _text(String text) => find.textContaining(text, findRichText: true);

void main() {
  group('MdNotationPlugin', () {
    testWidgets('a provenance div is collapsed and opens on a tap', (
      tester,
    ) async {
      await _pump(
        tester,
        '# Notes\n\nBefore.\n\n::: {.provenance}\n'
        'Taken from the kickoff.\n:::\n\nAfter.\n',
      );
      expect(_text('▸ provenance — Taken from the kickoff.'), findsOneWidget);
      expect(_text(':::'), findsNothing);
      await tester.tap(_text('▸ provenance'));
      await tester.pumpAndSettle();
      expect(_text('▾ provenance'), findsOneWidget);
      expect(find.text('Taken from the kickoff.'), findsOneWidget);
    });

    testWidgets('a derived div is shown without its fences', (tester) async {
      await _pump(tester, '# A\n\n::: derived\nComputed **total**.\n:::\n');
      expect(_text('Computed'), findsOneWidget);
      expect(_text('derived'), findsNothing);
      expect(_text(':::'), findsNothing);
    });

    testWidgets('a refs div is compact', (tester) async {
      await _pump(tester, '# A\n\n::: {.refs}\n- FRE-1\n- FRE-2\n:::\n');
      expect(_text('FRE-1'), findsOneWidget);
      expect(_text('▸'), findsNothing);
    });

    testWidgets('a trace citation is a marker with its ids on hover', (
      tester,
    ) async {
      await _pump(tester, '# A\n\nThe limit holds (-> FRE-12).\n');
      expect(_text('(->'), findsNothing);
      expect(find.text('†'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'trace: FRE-12',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a dimmed aside span keeps its text', (tester) async {
      await _pump(
        tester,
        '# A\n\nMain [a side remark]{.aside} text.\n',
        modes: const NotationReadingModes().withChoice(
          'aside',
          span: NotationReadingMode.dimmed,
        ),
      );
      expect(find.text('a side remark'), findsOneWidget);
      expect(_text('{.aside}'), findsNothing);
    });

    testWidgets('a nested span inside a shown span is read', (tester) async {
      await _pump(
        tester,
        '# A\n\nSee [the rule (-> FRE-3) applies]{.linked} here.\n',
      );
      expect(_text('the rule'), findsOneWidget);
      expect(find.text('†'), findsOneWidget);
      expect(_text('{.linked}'), findsNothing);
    });

    testWidgets('an unclosed div runs to the end of the text', (tester) async {
      await _pump(tester, '# A\n\n::: {.aside}\nNever closed.\n\nStill in.\n');
      expect(_text('▸ aside — Never closed.'), findsOneWidget);
      expect(_text('Still in.'), findsNothing);
    });

    testWidgets('show all opens every kind', (tester) async {
      await _pump(
        tester,
        '# A\n\n::: {.editorial}\nCheck this.\n:::\n\nText (-> FRE-1).\n',
        modes: const NotationReadingModes(showAll: true),
      );
      expect(_text('Check this.'), findsOneWidget);
      expect(_text('▸'), findsNothing);
      expect(_text('FRE-1'), findsOneWidget);
      expect(find.text('†'), findsNothing);
    });
  });
}
