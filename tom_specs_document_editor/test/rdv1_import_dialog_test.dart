/// The Markdown import of a stripped rendition offers three ways, and the
/// export suggests the rendition's name (tom_forge 05d_rdv1, reading_view
/// part *The TomSpecs editor*; `tom_specs_editor_specification.md` §15.2).
///
/// A rendition with a readable header whose `drop` list is not empty was
/// made without some kinds of the notation: imported as a full overwrite it
/// would delete them from the document of record. The dialog then offers to
/// cancel (naming the command-line merge), to merge it back onto the open
/// document (three ways from the document at the header's commit when the
/// open one moved since), or to import it as it is.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocumentStrip, SpecReadableSource, SpecStripOptions;

import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'support/review_store_support.dart';
import 'support/texts_support.dart';

const _overview = 'D00/D00-OVR';
const _header = 'D00/D00-HDR';
const _commit = 'abc1234';
const _note = '::: {.provenance}\nFrom the kickoff.\n:::';

Map<String, dynamic> _json() => {
  'roots': [
    {'type': 'DemoDoc', 'title': 'Demo Document', 'sectionId': 'D00'},
  ],
  'classes': {
    'DemoDoc': {
      'name': 'DemoDoc',
      'sectionId': 'D00',
      'fields': [
        {'name': 'overview', 'kind': 'content', 'sectionId': 'D00-OVR'},
        {
          'name': 'header',
          'kind': 'form',
          'sectionId': 'D00-HDR',
          'formFields': [
            {'name': 'author', 'label': 'Author', 'type': 'String'},
          ],
        },
      ],
    },
  },
};

Future<SpecDocumentController> _controller() async {
  final c = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future<SpecModel>.value(SpecModel.fromJson(_json())),
    review: memoryReviewStore(),
  );
  await c.ensureLoaded();
  c.setContent(_overview, 'The limit holds.\n\n$_note\n\nMore text.');
  c.setFormField(_header, 'author', 'Ada');
  addTearDown(c.dispose);
  return c;
}

/// [c]'s document as a rendition without its provenance notes, its header
/// naming the document's revision now and [_commit].
String _stripped(SpecDocumentController c) {
  final strip = SpecDocumentStrip.strip(
    c.document,
    SpecStripOptions(drop: {'provenance'}),
    model: c.model,
    source: SpecReadableSource(
      file: 'demo.tomspecs.yaml',
      revision: c.documentRevision(),
      commit: _commit,
    ),
  );
  expect(strip.ok, isTrue, reason: '${strip.findings}');
  return strip.readable!;
}

Future<void> _pump(
  WidgetTester tester,
  SpecDocumentController c, {
  SpecReadableBaseLoader? readableBase,
}) async {
  await tester.binding.setSurfaceSize(const Size(900, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MarkdownImportDialog(controller: c, readableBase: readableBase),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Enters [text] and presses Import.
Future<void> _import(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.widgetWithText(FilledButton, 'Import'));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

Finder _text(String text) => find.textContaining(text);

void main() {
  group('RDV1-IMP the three ways of a stripped rendition', () {
    testWidgets('RDV1-IMP-1: a stripped rendition is not imported at once: '
        'the dialog names the kinds it deletes and the command-line merge', (
      tester,
    ) async {
      final c = await _controller();
      await _pump(tester, c);
      await _import(tester, _stripped(c));

      expect(find.byKey(const ValueKey('md-import-stripped')), findsOneWidget);
      expect(_text('made without: provenance'), findsOneWidget);
      expect(_text('tomspecs :spec-render --merge-onto'), findsOneWidget);
      expect(c.content(_overview), contains(_note));
    });

    testWidgets('RDV1-IMP-2: cancel imports nothing', (tester) async {
      final c = await _controller();
      final before = c.document.captureState().fingerprint;
      await _pump(tester, c);
      await _import(tester, _stripped(c));
      await _tapKey(tester, 'md-import-cancel');

      expect(find.byKey(const ValueKey('md-import-stripped')), findsNothing);
      expect(c.document.captureState().fingerprint, before);
    });

    testWidgets('RDV1-IMP-3: import as it is overwrites, deleting the dropped '
        'kinds', (tester) async {
      final c = await _controller();
      await _pump(tester, c);
      await _import(tester, _stripped(c));
      await _tapKey(tester, 'md-import-as-is');

      expect(c.content(_overview), 'The limit holds.\n\nMore text.');
      expect(_text('cleanly'), findsOneWidget);
    });

    testWidgets('RDV1-IMP-4: merge it back keeps the dropped notes and takes '
        'the edit, as one undo entry', (tester) async {
      final c = await _controller();
      await _pump(tester, c);
      final edited = _stripped(
        c,
      ).replaceFirst('The limit holds.', 'The limit still holds.');
      await _import(tester, edited);
      await _tapKey(tester, 'md-import-merge');

      expect(
        c.content(_overview),
        'The limit still holds.\n\n$_note\n\nMore text.',
      );
      expect(_text('Merged 1 value back.'), findsOneWidget);
      expect(_text('three ways'), findsNothing);
      await c.undo();
      expect(c.content(_overview), 'The limit holds.\n\n$_note\n\nMore text.');
    });

    testWidgets('RDV1-IMP-5: a document changed since the export is merged '
        'three ways from the document at the header\'s commit', (tester) async {
      final c = await _controller();
      final then = c.encodeDocSpecs();
      final edited = _stripped(
        c,
      ).replaceFirst('The limit holds.', 'The limit still holds.');
      c.setFormField(_header, 'author', 'Grace'); // moved since the export
      final asked = <SpecReadableSource>[];
      await _pump(
        tester,
        c,
        readableBase: (source) async {
          asked.add(source);
          return then;
        },
      );
      await _import(tester, edited);
      await _tapKey(tester, 'md-import-merge');

      expect(asked.single.commit, _commit);
      expect(
        c.content(_overview),
        'The limit still holds.\n\n$_note\n\nMore text.',
      );
      expect(c.formField(_header, 'author'), 'Grace');
      expect(_text('merged three ways'), findsOneWidget);
    });

    testWidgets('RDV1-IMP-6: a changed document without a base is not '
        'merged, and says why', (tester) async {
      final c = await _controller();
      final edited = _stripped(c);
      c.setFormField(_header, 'author', 'Grace');
      await _pump(tester, c);
      await _import(tester, edited);
      await _tapKey(tester, 'md-import-merge');

      expect(find.byKey(const ValueKey('md-import-merge-failed')), findsOne);
      expect(_text('moved since the export'), findsOneWidget);
      expect(c.content(_overview), contains(_note));
    });

    testWidgets('RDV1-IMP-7: a value changed on both sides is a conflict, '
        'shown, and nothing is merged', (tester) async {
      final c = await _controller();
      final then = c.encodeDocSpecs();
      final edited = _stripped(
        c,
      ).replaceFirst('The limit holds.', 'The limit still holds.');
      c.setContent(
        _overview,
        'The limit holds firmly.\n\n$_note\n\nMore text.',
      );
      await _pump(tester, c, readableBase: (_) async => then);
      await _import(tester, edited);
      await _tapKey(tester, 'md-import-merge');

      expect(find.byKey(const ValueKey('md-import-merge-failed')), findsOne);
      expect(_text('CONFLICT $_overview'), findsOneWidget);
      expect(
        c.content(_overview),
        'The limit holds firmly.\n\n$_note\n\nMore text.',
      );
    });
  });

  group('RDV1-IMP plain imports', () {
    testWidgets('RDV1-IMP-8: a rendition without a drop list imports at '
        'once', (tester) async {
      final c = await _controller();
      final md = c.exportMarkdown('D00').replaceFirst('| Ada |', '| Lin |');
      await _pump(tester, c);
      await _import(tester, md);

      expect(find.byKey(const ValueKey('md-import-stripped')), findsNothing);
      expect(c.formField(_header, 'author'), 'Lin');
    });

    testWidgets('RDV1-IMP-9: the rejection report names the form tables\' '
        'reasons', (tester) async {
      final c = await _controller();
      final md = c
          .exportMarkdown('D00')
          .replaceFirst(
            '| Author | Ada |',
            '| Author | Ada |\n| Author | Lin |\n| Editor | Bo |',
          );
      await _pump(tester, c);
      await _import(tester, md);

      expect(_text('given twice'), findsOneWidget);
      expect(_text('names no field of this form'), findsOneWidget);
    });
  });
}
