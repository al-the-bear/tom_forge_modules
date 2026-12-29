// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Three details of the full editor (`tom_specs_editor_specification.md`
/// §23.1, §23.4, §14) on fixture documents: tracked edits in authoring under
/// the per-document switch (DE4), a search hit's matched text highlighted in
/// the tree and in the reading view, and a search naming each section a
/// projection root shares with the Solution Blueprint once.
library;

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show forgeTypingPause;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

import '../support/review_store_support.dart';
import '../support/texts_support.dart';

const _dir = 'test/fixtures/conformance';
const _now = '2026-12-16T10:00+01:00';

final _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/model.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);
final _tree = buildSomMetaTree(_model);

/// The conformance fixture document (alice's and bob's marks in DEMO/SUM, a
/// plain DEMO/MIX/tail, a form with an unsigned insertion).
Map<String, dynamic> _state() =>
    (((jsonDecode(File('$_dir/review_form_cases.json').readAsStringSync())
                        as Map<String, dynamic>)['cases']
                    as List)
                .first
            as Map<String, dynamic>)['state']
        as Map<String, dynamic>;

Future<SpecDocumentController> _controller() async {
  final doc = SpecDocument()
    ..loadJson(jsonDecode(jsonEncode(_state())) as Map<String, dynamic>);
  final c = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future.value(_model),
    review: ReviewStore.inDocument(),
  );
  await c.loadDocSpecsText(
    SpecDocumentYaml.encode(document: doc, tree: _tree, modelVersion: '1.0'),
  );
  addTearDown(c.dispose);
  return c;
}

Future<SpecEditorSession> _pump(
  WidgetTester tester,
  SpecDocumentController c, {
  MdBrowserTrackingMemory? memory,
}) async {
  final session = SpecEditorSession(
    controller: c,
    author: 'carol',
    clock: () => _now,
    documentKey: 'demo.tomspecs.yaml',
    trackingMemory: memory,
  );
  addTearDown(session.dispose);
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SpecDocumentPane(controller: c, session: session),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

/// The [TextField] inside the widget keyed [key].
TextField _fieldIn(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(of: _key(key), matching: find.byType(TextField)).first,
);

/// Edits the tracked field keyed [key]: [edit] gives the new text and caret
/// from the shown one; then the focus leaves, which writes it.
Future<void> _editTracked(
  WidgetTester tester,
  String key,
  (String, int) Function(String shown) edit,
) async {
  final finder = find
      .descendant(of: _key(key), matching: find.byType(TextField))
      .first;
  await tester.ensureVisible(finder);
  await tester.showKeyboard(finder);
  await tester.pump();
  final controller = tester.widget<TextField>(finder).controller!;
  final (text, caret) = edit(controller.text);
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: caret),
  );
  await tester.pump();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

/// The texts [span] draws on [background].
List<String> _onBackground(InlineSpan span, Color background) {
  final out = <String>[];
  span.visitChildren((s) {
    if (s is TextSpan &&
        s.text != null &&
        s.style?.backgroundColor == background) {
      out.add(s.text!);
    }
    return true;
  });
  return out;
}

void main() {
  group('track changes in authoring (tom_specs_editor_specification.md §23.1, DE4)', () {
    testWidgets('TC-1: the switch follows the mode, a document\'s switch '
        'overrides it, and the reading view\'s button is the same switch', (
      tester,
    ) async {
      final c = await _controller();
      final memory = MdBrowserTrackingMap();
      final session = await _pump(tester, c, memory: memory);
      // Authoring: off, the plain field.
      expect(session.trackChanges, isFalse);
      expect(_key('content:DEMO/MIX/tail'), findsOneWidget);
      expect(_key('tracked-content:DEMO/MIX/tail'), findsNothing);

      // Review: on, without being switched.
      session.mode = SpecEditorMode.review;
      await tester.pumpAndSettle();
      expect(session.trackChanges, isTrue);
      expect(session.reading.browser.tracking, isTrue);

      // The reading view's button switches it off for the document; back in
      // authoring it stays off, then the chip switches it on there.
      session.reading.browser.tracking = false;
      await tester.pumpAndSettle();
      expect(session.trackChanges, isFalse);
      expect(memory.trackingOf('demo.tomspecs.yaml'), isFalse);
      session.mode = SpecEditorMode.authoring;
      await tester.pumpAndSettle();
      expect(session.trackChanges, isFalse);
      await _tap(tester, _key('editor-track-changes'));
      expect(session.trackChanges, isTrue);
      expect(session.reading.browser.tracking, isTrue);
      expect(_key('tracked-content:DEMO/MIX/tail'), findsOneWidget);
    });

    testWidgets('TC-2: a value typed with the switch on is the reviewer\'s '
        'tracked change through setMarked, shown as typed, and one undo step', (
      tester,
    ) async {
      final c = await _controller();
      final session = await _pump(tester, c);
      session.trackChanges = true;
      await tester.pumpAndSettle();

      // "Tail text." → "Tail text, kept.": the removed full stop stays,
      // struck through, while typing.
      await _editTracked(tester, 'tracked-content:DEMO/MIX/tail', (shown) {
        final at = shown.length;
        return ('$shown, kept', at + ', kept'.length);
      });
      final stored = c.content('DEMO/MIX/tail')!;
      expect(stored, contains('{@carol $_now}'));
      expect(MdTrackedText.parse(stored).accepted, 'Tail text., kept');
      // The same as the runtime's setMarked writes for that text.
      final expected = SpecDocument()
        ..loadJson({
          'content': {'DEMO/MIX/tail': 'Tail text.'},
        });
      SpecReviewAnnotations(expected, clock: () => _now).setMarked(
        path: 'DEMO/MIX/tail',
        text: 'Tail text., kept',
        author: 'carol',
      );
      expect(stored, expected.content('DEMO/MIX/tail'));

      await c.undo();
      await tester.pumpAndSettle();
      expect(c.content('DEMO/MIX/tail'), 'Tail text.');
    });

    testWidgets('TC-3: an edit inside another author\'s mark is a mark of the '
        'reviewer\'s beside it; the other author\'s mark stays', (
      tester,
    ) async {
      final c = await _controller();
      final session = await _pump(tester, c);
      session.trackChanges = true;
      await tester.pumpAndSettle();
      expect(c.content('DEMO/SUM'), contains('{++ on kiosks ++}{@alice'));

      // "public " typed inside alice's insertion "on kiosks": her mark is
      // split around the reviewer's own.
      await _editTracked(tester, 'tracked-content:DEMO/SUM', (shown) {
        final at = shown.indexOf('kiosks');
        return (
          '${shown.substring(0, at)}public ${shown.substring(at)}',
          at + 'public '.length,
        );
      });
      final stored = c.content('DEMO/SUM')!;
      expect(
        stored,
        contains(
          '{++ on ++}{@alice 2026-11-03T08:02+01:00} '
          '{++ public ++}{@carol $_now} '
          '{++ kiosks ++}{@alice 2026-11-03T08:02+01:00}',
        ),
      );
      expect(MdTrackedText.parse(stored).accepted, contains('public kiosks'));
      // Alice's other change stays hers.
      expect(stored, contains('{~~ 30 ~> 15 ~~}'));
      // Bob's highlight and the question stay as written.
      expect(stored, contains('{== this ==}{>> unclear <<}{@bob'));
      expect(stored, contains('**❓ BQ-90'));
    });

    testWidgets('TC-4: with the switch off a typed value is stored as typed, '
        'untracked', (tester) async {
      final c = await _controller();
      await _pump(tester, c);
      final field = find
          .descendant(
            of: _key('content:DEMO/MIX/tail'),
            matching: find.byType(TextField),
          )
          .first;
      await tester.enterText(field, 'Tail text changed.');
      await tester.pumpAndSettle();
      expect(c.content('DEMO/MIX/tail'), 'Tail text changed.');
      // The typing pause that ends the undo step.
      await tester.pump(forgeTypingPause * 2);
    });
  });

  group('a search hit highlights its matched text (tom_specs_editor_specification.md §23.4)', () {
    testWidgets('SH-1: in the tree, the hit\'s value shows the matched text '
        'on the search-hit background', (tester) async {
      final c = await _controller();
      await _pump(tester, c);
      await _tap(tester, _key('editor-search'));
      await tester.enterText(_key('search-text'), 'TAIL');
      await _tap(tester, _key('search-run'));

      final hit = c.searchHit.value!;
      expect(hit.path, startsWith('DEMO/MIX/tail'));
      expect(hit.terms.terms, ['Tail']);
      final background = MdBrowserStyle.of(
        ThemeData().colorScheme,
      ).searchHitBackground;
      final field = _fieldIn(tester, 'content:DEMO/MIX/tail');
      final span = field.controller!.buildTextSpan(
        context: tester.element(_key('content:DEMO/MIX/tail')),
        withComposing: false,
      );
      expect(_onBackground(span, background), ['Tail']);
      // Another value is not highlighted.
      final other = _fieldIn(tester, 'content:DEMO/SUM').controller!;
      expect(
        _onBackground(
          other.buildTextSpan(
            context: tester.element(_key('content:DEMO/SUM')),
            withComposing: false,
          ),
          background,
        ),
        isEmpty,
      );

      // Closing the search highlights nothing.
      await _tap(tester, _key('editor-search'));
      expect(c.searchHit.value, isNull);
    });

    testWidgets('SH-2: in the reading view, the hit\'s section shows the '
        'matched text on the search-hit background', (tester) async {
      final c = await _controller();
      final session = await _pump(tester, c);
      session.mode = SpecEditorMode.review;
      await tester.pumpAndSettle();
      await _tap(tester, _key('editor-search'));
      await tester.enterText(_key('search-text'), 'inactivity');
      await _tap(tester, _key('search-run'));

      final browser = session.reading.browser;
      expect(browser.searchHighlight, isNotNull);
      expect(browser.searchHighlight!.terms, ['inactivity']);
      final background = MdBrowserStyle.of(
        ThemeData().colorScheme,
      ).searchHitBackground;
      final drawn = <String>[
        for (final rich in tester.widgetList<RichText>(find.byType(RichText)))
          ..._onBackground(rich.text, background),
      ];
      expect(drawn, ['inactivity']);
    });
  });

  group('a search over projection roots (tom_specs_editor_specification.md §23.4, §14)', () {
    testWidgets('PS-1: a section a projection root shares with the Solution '
        'Blueprint is one hit, under the root shown', (tester) async {
      final model = (await tester.runAsync(loadSpecModelFromAsset))!;
      final c = SpecDocumentController(
        texts: specDocumentTestTexts(),
        modelFuture: Future.value(model),
        review: memoryReviewStore(),
      );
      addTearDown(c.dispose);
      await c.ensureLoaded();
      const sbp =
          'SBP/introductionAndScope/requirements/functionalRequirements/content';
      const rsp = 'RSP/functionalRequirements/content';
      expect(c.storagePathFor(rsp), c.storagePathFor(sbp));
      c.setContent(sbp, 'Each zebracorn order is captured once.');
      final search = SpecDocumentSearch(c);

      // The engine reaches the one stored value through both roots.
      final page = await search.search(
        const SpecQuery(text: 'zebracorn'),
        pageSize: 50,
      );
      expect([
        for (final m in page.matches) m.path,
      ], unorderedEquals([sbp, rsp]));

      final all = await search.searchAll(const SpecQuery(text: 'zebracorn'));
      expect([for (final m in all.matches) m.path], [sbp]);
      expect(all.more, isFalse);
      final fromRsp = await search.searchAll(
        const SpecQuery(text: 'zebracorn'),
        preferRoot: 'RSP',
      );
      expect([for (final m in fromRsp.matches) m.path], [rsp]);
    });
  });
}
