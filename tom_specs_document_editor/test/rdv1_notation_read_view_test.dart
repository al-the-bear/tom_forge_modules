/// A value holding the reading notation is shown as a read view while it is
/// not being edited (tom_forge 04b_rdv1, reading_view part *The TomSpecs
/// editor*; `tom_specs_editor_specification.md` §13).
///
/// Each div, span and citation is shown in the mode the reader's reading
/// modes give its kind; a tap on the read view (not on a toggle or marker)
/// focuses the field and shows the source; a value without notation keeps
/// its plain field.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'support/review_store_support.dart';
import 'support/texts_support.dart';

const _notes = 'D00/D00-NOT';
const _header = 'D00/D00-HDR';

Map<String, dynamic> _json() => {
  'roots': [
    {'type': 'DemoDoc', 'title': 'Demo Document', 'sectionId': 'D00'},
  ],
  'classes': {
    'DemoDoc': {
      'name': 'DemoDoc',
      'sectionId': 'D00',
      'fields': [
        {'name': 'notes', 'kind': 'content', 'sectionId': 'D00-NOT'},
        {
          'name': 'header',
          'kind': 'form',
          'sectionId': 'D00-HDR',
          'formFields': [
            {'name': 'author', 'label': 'Author', 'type': 'String'},
            {'name': 'purpose', 'label': 'Purpose', 'type': 'String'},
          ],
        },
      ],
    },
  },
};

Future<SpecDocumentController> _controller({
  String? notes,
  String? purpose,
  bool strict = false,
}) async {
  final controller = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future<SpecModel>.value(SpecModel.fromJson(_json())),
    review: memoryReviewStore(),
    strictHeadlineEditing: false,
    strictValidation: strict,
  );
  await controller.ensureLoaded();
  if (notes != null) controller.setContent(_notes, notes);
  if (purpose != null) controller.setFormField(_header, 'purpose', purpose);
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pumpPane(
  WidgetTester tester,
  SpecDocumentController controller,
) async {
  await tester.binding.setSurfaceSize(const Size(1200, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SpecDocumentPane(controller: controller)),
    ),
  );
  await tester.pumpAndSettle();
}

/// The read view of [source] alone, under [modes].
Future<void> _pumpView(
  WidgetTester tester,
  String source, {
  NotationReadingModes modes = const NotationReadingModes(),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SpecReadingScope(modes: modes, child: SpecNotationView(source)),
      ),
    ),
  );
  await tester.pump();
}

Finder _text(String text) => find.textContaining(text, findRichText: true);

/// The style of the text span holding [text] inside the rich text of the
/// view.
TextStyle? _styleOf(WidgetTester tester, String text) {
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    TextStyle? found;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) {
        found = span.style;
        return false;
      }
      return true;
    });
    if (found != null) return found;
  }
  return null;
}

Finder _readView(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byKey(const ValueKey('spec-value-read-view')),
);

Finder _textField(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

void main() {
  group('RDV1-READ each kind in its mode', () {
    testWidgets('RDV1-READ-1: a provenance div is collapsed to one line and '
        'opens on a tap', (tester) async {
      await _pumpView(
        tester,
        'Before.\n\n::: {.provenance}\nTaken from the kickoff.\n:::\n\nAfter.',
      );
      expect(_text('▸ provenance — Taken from the kickoff.'), findsOneWidget);
      expect(_text(':::'), findsNothing);
      expect(_text('Before.'), findsOneWidget);
      expect(_text('After.'), findsOneWidget);

      await tester.tap(_text('▸ provenance'));
      await tester.pump();
      expect(_text('▾ provenance'), findsOneWidget);
      expect(find.text('Taken from the kickoff.'), findsOneWidget);
    });

    testWidgets('RDV1-READ-2: a derived div is shown without its fences', (
      tester,
    ) async {
      await _pumpView(tester, '::: derived\nComputed **total**.\n:::');
      expect(_text('Computed'), findsOneWidget);
      expect(_text('derived'), findsNothing);
      expect(_text(':::'), findsNothing);
      expect(_styleOf(tester, 'total')?.fontWeight, FontWeight.bold);
    });

    testWidgets('RDV1-READ-3: a refs div is compact', (tester) async {
      await _pumpView(tester, 'Text.\n\n::: {.refs}\n- FRE-1\n:::');
      final body = _styleOf(tester, 'Text.')!.fontSize!;
      expect(_styleOf(tester, 'FRE-1')!.fontSize, lessThan(body));
      expect(_text('▸'), findsNothing);
    });

    testWidgets('RDV1-READ-4: a trace citation is a marker with its ids on '
        'hover; a tap opens its text in place', (tester) async {
      await _pumpView(tester, 'The limit holds (-> FRE-12).');
      expect(_text('(->'), findsNothing);
      expect(_text('FRE-12'), findsNothing);
      expect(find.text('†'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'trace: FRE-12',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('†'));
      await tester.pump();
      expect(_text('FRE-12'), findsOneWidget);
    });

    testWidgets('RDV1-READ-5: an aside span chosen dimmed is muted', (
      tester,
    ) async {
      await _pumpView(
        tester,
        'Main [a side remark]{.aside} text.',
        modes: const NotationReadingModes().withChoice(
          'aside',
          span: NotationReadingMode.dimmed,
        ),
      );
      expect(_text('{.aside}'), findsNothing);
      final main = _styleOf(tester, 'Main ')!;
      final aside = _styleOf(tester, 'a side remark')!;
      expect(aside.color, isNot(main.color));
    });

    testWidgets('RDV1-READ-6: an unknown kind is shown, its markers hidden', (
      tester,
    ) async {
      await _pumpView(tester, 'A [sidebar note]{.sidebar} here.');
      expect(_text('sidebar note'), findsOneWidget);
      expect(_text('{.sidebar}'), findsNothing);
      expect(find.text('†'), findsNothing);
    });

    testWidgets('RDV1-READ-7: a rejected div is collapsed', (tester) async {
      await _pumpView(tester, '::: {.rejected}\nUnplaced text.\n:::');
      expect(_text('▸ rejected — Unplaced text.'), findsOneWidget);
    });

    testWidgets('RDV1-READ-8: show all marked text opens every kind', (
      tester,
    ) async {
      await _pumpView(
        tester,
        '::: {.editorial}\nCheck this.\n:::\n\nText (-> FRE-1).',
        modes: const NotationReadingModes(showAll: true),
      );
      expect(find.text('Check this.'), findsOneWidget);
      expect(_text('▸'), findsNothing);
      expect(_text('FRE-1'), findsOneWidget);
      expect(find.text('†'), findsNothing);
    });
  });

  group('RDV1-NEST nesting and unclosed divs', () {
    testWidgets('RDV1-NEST-1: a span nested in a shown span is read in its '
        'own mode', (tester) async {
      await _pumpView(
        tester,
        'See [the rule [as agreed]{.aside} (-> FRE-3) applies]{.linked}.',
      );
      expect(_text('the rule'), findsOneWidget);
      expect(_text('applies'), findsOneWidget);
      expect(_text('{.linked}'), findsNothing);
      expect(_text('as agreed'), findsNothing);
      // The aside and the citation are markers inside the linked text.
      expect(find.text('†'), findsNWidgets(2));
    });

    testWidgets('RDV1-NEST-2: a span inside a shown div is read', (
      tester,
    ) async {
      await _pumpView(
        tester,
        '::: {.linked}\nLinked [aside]{.aside} text.\n:::',
        modes: const NotationReadingModes().withChoice(
          'linked',
          block: NotationReadingMode.shown,
        ),
      );
      expect(_text('Linked '), findsOneWidget);
      expect(find.text('†'), findsOneWidget);
    });

    testWidgets('RDV1-NEST-3: an unclosed div is closed at the end of the '
        'value', (tester) async {
      await _pumpView(
        tester,
        'Lead.\n\n::: {.aside}\nNever closed.\n\nStill inside.',
      );
      expect(_text('Lead.'), findsOneWidget);
      expect(_text('▸ aside — Never closed.'), findsOneWidget);
      expect(_text('Still inside.'), findsNothing);
      await tester.tap(_text('▸ aside'));
      await tester.pump();
      expect(_text('Still inside.'), findsOneWidget);
    });
  });

  group('RDV1-FIELD the read view in the document tree', () {
    testWidgets('RDV1-FIELD-1: a value with notation is a read view; a tap '
        'focuses the field and shows the source; leaving it reads again', (
      tester,
    ) async {
      const source = 'The limit (-> FRE-12) holds.';
      final controller = await _controller(notes: source);
      await _pumpPane(tester, controller);

      const key = 'content:$_notes';
      expect(_readView(key), findsOneWidget);
      expect(_textField(key), findsNothing);
      expect(find.text('†'), findsOneWidget);

      await tester.tap(_text('The limit'));
      await tester.pumpAndSettle();
      expect(_readView(key), findsNothing);
      final field = tester.widget<TextField>(_textField(key));
      expect(field.controller!.text, source);
      expect(field.focusNode!.hasFocus, isTrue);

      field.focusNode!.unfocus();
      await tester.pumpAndSettle();
      expect(_readView(key), findsOneWidget);
      expect(controller.content(_notes), source);
    });

    testWidgets('RDV1-FIELD-2: a tap on a marker opens it and keeps the read '
        'view', (tester) async {
      final controller = await _controller(notes: 'The limit (-> FRE-12).');
      await _pumpPane(tester, controller);
      await tester.tap(find.text('†'));
      await tester.pumpAndSettle();
      expect(_readView('content:$_notes'), findsOneWidget);
      expect(_text('FRE-12'), findsOneWidget);
    });

    testWidgets(
      'RDV1-FIELD-3: a value without notation keeps its plain field',
      (tester) async {
        final controller = await _controller(notes: 'Plain [text] (here).');
        await _pumpPane(tester, controller);
        expect(_readView('content:$_notes'), findsNothing);
        expect(_textField('content:$_notes'), findsOneWidget);
      },
    );

    testWidgets('RDV1-FIELD-4: a form field with notation reads in its grid '
        'cell', (tester) async {
      final controller = await _controller(
        purpose: 'Ordering [for now]{.editorial}.',
      );
      await _pumpPane(tester, controller);
      const key = 'form:$_header/purpose';
      expect(_readView(key), findsOneWidget);
      await tester.tap(_text('Ordering'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_textField(key)).controller!.text,
        'Ordering [for now]{.editorial}.',
      );
    });

    testWidgets('RDV1-FIELD-5: the show-all switch sets the reading modes', (
      tester,
    ) async {
      final controller = await _controller(
        notes: '::: {.provenance}\nFrom the kickoff.\n:::',
      );
      await _pumpPane(tester, controller);
      expect(_text('▸ provenance'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('spec-show-all-marked')));
      await tester.pumpAndSettle();
      expect(controller.readingModes.value.showAll, isTrue);
      expect(_text('▸ provenance'), findsNothing);
      expect(find.text('From the kickoff.'), findsOneWidget);
    });
  });

  group('RDV1-DIAG notation findings on the diagnostics badge', () {
    testWidgets('RDV1-DIAG-1: in strict mode an unclosed div is a finding of '
        'its field', (tester) async {
      final controller = await _controller(
        notes: '::: {.aside}\nNever closed.',
        strict: true,
      );
      await _pumpPane(tester, controller);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Tooltip && (w.message ?? '').contains('• unclosedDiv: line'),
        ),
        findsOneWidget,
      );
      expect(controller.notationFindings().map((f) => f.code), ['unclosedDiv']);
    });

    testWidgets('RDV1-DIAG-2: without strict mode no finding shows', (
      tester,
    ) async {
      final controller = await _controller(notes: '::: {.aside}\nOpen.');
      await _pumpPane(tester, controller);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && (w.message ?? '').contains('unclosedDiv'),
        ),
        findsNothing,
      );
    });
  });
}
