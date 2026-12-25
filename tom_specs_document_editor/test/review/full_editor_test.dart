// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The full TomSpecs editor (`tom_specs_editor_specification.md` §23) on the
/// conformance fixture document (the demo model of tom_som_conformance): the
/// two modes, review in the reading view, the reading options, search,
/// collapsing, the review badges and stepping, links with back and forward,
/// a team round's conflict, and the navigation contract.
library;

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import '../support/texts_support.dart';

const _dir = 'test/fixtures/conformance';
const _now = '2026-11-07T14:05+01:00';

final _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/model.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);
final _tree = buildSomMetaTree(_model);

/// The fixture document every conformance case starts from.
Map<String, dynamic> _state() =>
    (((jsonDecode(File('$_dir/review_form_cases.json').readAsStringSync())
                        as Map<String, dynamic>)['cases']
                    as List)
                .first
            as Map<String, dynamic>)['state']
        as Map<String, dynamic>;

String _yamlOf(SpecDocument d) =>
    SpecDocumentYaml.encode(document: d, tree: _tree, modelVersion: '1.0');

Future<SpecDocumentController> _controller([
  Map<String, dynamic>? state,
]) async {
  final doc = SpecDocument()
    ..loadJson(
      jsonDecode(jsonEncode(state ?? _state())) as Map<String, dynamic>,
    );
  final c = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future.value(_model),
    review: ReviewStore.inDocument(),
  );
  await c.loadDocSpecsText(_yamlOf(doc));
  return c;
}

Future<SpecEditorSession> _pump(
  WidgetTester tester,
  SpecDocumentController c, {
  SpecReadingOptionsMemory? memory,
  void Function(String, String?)? onExternalMarkdown,
  void Function(MdBrowserLink)? onLink,
}) async {
  final session = SpecEditorSession(
    controller: c,
    author: 'bea',
    clock: () => _now,
    documentKey: 'demo.tomspecs.yaml',
    readingMemory: memory,
    onExternalMarkdown: onExternalMarkdown,
    onLink: onLink,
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

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  group('modes and review', () {
    testWidgets('FE-1: review mode reads the document in the MD Browser '
        'component; a question answered there lands in the YAML; undo takes '
        'it back; authoring shows it', (tester) async {
      final c = await _controller();
      addTearDown(c.dispose);
      final session = await _pump(tester, c);
      expect(find.byType(SpecDocumentTreeView), findsOneWidget);
      await _tap(tester, find.text('Review'));
      expect(session.mode, SpecEditorMode.review);
      expect(find.byType(MdBrowserView), findsOneWidget);
      // Track changes is on while reviewing (DE4).
      expect(session.reading.browser.tracking, isTrue);
      await _tap(tester, _key('md-answer-BQ-90'));
      await tester.enterText(_key('md-inline-editor-text'), '(a) only kiosks');
      await _tap(tester, _key('md-inline-editor-save'));
      expect(
        c.document.content('DEMO/SUM'),
        contains('**Answer (2026-11-07T14:05+01:00):** (a) only kiosks'),
      );
      expect(c.changeLog.entries.last.kind, SpecChangeKind.review);
      await c.undo();
      await tester.pumpAndSettle();
      expect(c.document.content('DEMO/SUM'), contains('> **Answer:**\n'));
      await c.redo();
      await _tap(tester, find.text('Authoring'));
      expect(find.byType(SpecDocumentTreeView), findsOneWidget);
      expect(
        find.textContaining('(a) only kiosks', findRichText: true),
        findsWidgets,
      );
    });
  });

  group('reading options', () {
    testWidgets('FE-2: annotations hidden read as if every mark were '
        'accepted (read only); empty sections show as chips that open them '
        'in authoring; the options are remembered per document', (
      tester,
    ) async {
      final c = await _controller({
        'content': {'DEMO/SUM': 'Short {++ and clear ++}{@alice $_now} text.'},
      });
      addTearDown(c.dispose);
      final memory = SpecReadingOptionsMap();
      final session = await _pump(tester, c, memory: memory);
      await _tap(tester, find.text('Review'));
      final reading = session.reading;
      expect(reading.shownText, contains('{++ and clear ++}'));
      await _tap(tester, _key('reading-annotations'));
      expect(reading.shownText, isNot(contains('{++')));
      expect(reading.shownText, contains('Short and clear text.'));
      expect(reading.browser.readOnly, isTrue);
      expect(_key('reading-read-only'), findsOneWidget);
      expect(memory.optionsOf('demo.tomspecs.yaml')?.showAnnotations, isFalse);
      // The document itself is unchanged.
      expect(c.document.content('DEMO/SUM'), contains('{++ and clear ++}'));
      await _tap(tester, _key('reading-annotations'));
      expect(reading.browser.readOnly, isFalse);
      // Empty sections as chips.
      await _tap(tester, _key('reading-empty'));
      expect(reading.shownText, contains('tomspecs-empty:DEMO/DET'));
      await reading.browser.follow('tomspecs-empty:DEMO/DET');
      await tester.pumpAndSettle();
      expect(session.mode, SpecEditorMode.authoring);
      expect(c.revealRequests.value?.path, 'DEMO/DET');
      // Larger text and the panel's width.
      await _tap(tester, find.text('Review'));
      await _tap(tester, _key('reading-larger'));
      expect(reading.options.fontScale, closeTo(1.1, 1e-9));
      await _tap(tester, _key('reading-column'));
      expect(reading.options.readingColumn, isFalse);
    });

    test('FE-3: secondary prose hidden and unmarked through the runtime\'s '
        'strip; a write while hidden is refused', () async {
      final c = await _controller({
        'content': {
          'DEMO/SUM': 'Core text.\n\n::: provenance\nFrom the workshop.\n:::',
        },
      });
      addTearDown(c.dispose);
      final r = SpecReadingController(controller: c, clock: () => _now);
      addTearDown(r.dispose);
      expect(r.shownText, contains('From the workshop.'));
      r.options = r.options.copyWith(secondary: SpecSecondaryProse.hidden);
      expect(r.shownText, isNot(contains('From the workshop.')));
      expect(r.browser.readOnly, isTrue);
      final out = await r.browser.answer(
        const MdBrowserTarget(MdBrowserItemKind.question, 0),
        'x',
      );
      expect(out.ok, isFalse);
      r.options = r.options.copyWith(secondary: SpecSecondaryProse.unmarked);
      expect(r.shownText, contains('From the workshop.'));
      expect(r.shownText, isNot(contains('::: provenance')));
    });
  });

  group('search', () {
    testWidgets('FE-4: text, section id, class and state through the '
        'engine; the hits are stepped through and revealed', (tester) async {
      final c = await _controller();
      addTearDown(c.dispose);
      final session = await _pump(tester, c);
      await _tap(tester, _key('editor-search'));
      await tester.enterText(_key('search-text'), 'KIOSKS');
      await _tap(tester, _key('search-run'));
      expect(find.text('1 of 1'), findsOneWidget);
      expect(c.revealRequests.value?.path, 'DEMO/SUM');
      expect(session.readingPosition.value, 'DEMO/SUM');
      // Case-sensitive: no hit.
      await _tap(tester, _key('search-case'));
      await _tap(tester, _key('search-run'));
      expect(find.text('No hit'), findsOneWidget);

      // The other dimensions, through the same engine.
      final byId = await session.search.search(
        const SpecQuery(sectionIdExact: 'DET'),
      );
      expect([for (final m in byId.matches) m.path], ['DEMO/DET']);
      final byPrefix = await session.search.search(
        const SpecQuery(sectionIdPrefix: 'MI'),
      );
      expect(byPrefix.matches.map((m) => m.path), contains('DEMO/MIX'));
      final detClass = c.resolve('DEMO/DET')!.type;
      final byClass = await session.search.search(
        SpecQuery(className: detClass),
      );
      expect(byClass.matches.map((m) => m.path), contains('DEMO/DET'));
      final empty = await session.search.search(
        const SpecQuery(state: SpecStateFilter.empty),
      );
      expect(empty.matches.map((m) => m.path), isNot(contains('DEMO/SUM')));
    });
  });

  group('collapsing', () {
    testWidgets('FE-5: a section collapses to its headline with its badge '
        'and what it hides; levels, all and none; kept with the review '
        'state and restored on open', (tester) async {
      final c = await _controller();
      addTearDown(c.dispose);
      await _pump(tester, c);
      expect(_key('review-badge:DEMO/SUM'), findsOneWidget);
      await _tap(tester, _key('collapse:DEMO/MIX'));
      expect(_key('collapsed:DEMO/MIX'), findsOneWidget);
      expect(_key('hidden:DEMO/MIX'), findsOneWidget);
      expect(find.text('Tail text.'), findsNothing);
      // Kept with the document's review state (Q10).
      final saved = c.encodeDocSpecs();
      expect(saved, contains('collapsed: true'));
      final again = SpecDocumentController(
        texts: specDocumentTestTexts(),
        modelFuture: Future.value(_model),
        review: ReviewStore.inDocument(),
      );
      addTearDown(again.dispose);
      await again.loadDocSpecsText(saved);
      expect(again.isCollapsed('DEMO/MIX'), isTrue);
      expect(again.isCollapsed('DEMO/SUM'), isFalse);
      // Collapse all, then expand all.
      c.collapseAll('DEMO');
      await tester.pumpAndSettle();
      expect(_key('collapsed:DEMO/SUM'), findsOneWidget);
      expect(_key('collapsed:DEMO/DET'), findsOneWidget);
      c.expandAll('DEMO');
      await tester.pumpAndSettle();
      expect(_key('collapsed:DEMO/SUM'), findsNothing);
      // To a level: level 1 shows the root's sections open.
      c.collapseToLevel('DEMO', 1);
      expect(c.isCollapsed('DEMO/SUM'), isFalse);
      // A reveal opens what hides its section.
      c.setCollapsed('DEMO/SUM', true);
      c.requestReveal('DEMO/SUM');
      await tester.pumpAndSettle();
      expect(c.isCollapsed('DEMO/SUM'), isFalse);
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('review items', () {
    testWidgets('FE-6: the badge counts a section\'s open questions, '
        'comments and marks; next and previous step through them', (
      tester,
    ) async {
      final c = await _controller();
      addTearDown(c.dispose);
      final session = await _pump(tester, c);
      final tally = session.items.tallyUnder('DEMO/SUM');
      expect(tally.questions, 1);
      expect(tally.comments, 1);
      expect(tally.marks, 5);
      expect(session.items.tallyUnder('DEMO/DET').marks, 1);
      await _tap(tester, _key('review-next'));
      final first = session.currentItem!;
      expect(first.path, 'DEMO/SUM');
      expect(c.revealRequests.value?.path, 'DEMO/SUM');
      await _tap(tester, _key('review-previous'));
      expect(session.currentItem!.path, 'DEMO/DET');
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('links', () {
    testWidgets('FE-7: a link inside the specification opens in the '
        'reading view with back and forward; an external Markdown document '
        'goes to the host\'s MD Browser; any other link to the host', (
      tester,
    ) async {
      final c = await _controller({
        'content': {
          'DEMO/SUM':
              'See [the details](#DET), [the notes](../notes/plan.md#goals) '
              'and [the site](https://example.com).',
          'DEMO/MIX/tail': 'Tail text.',
        },
        'forms': {
          'DEMO/DET': {'owner': 'Bob'},
        },
      });
      addTearDown(c.dispose);
      final external = <(String, String?)>[];
      final other = <String>[];
      final session = await _pump(
        tester,
        c,
        onExternalMarkdown: (path, anchor) => external.add((path, anchor)),
        onLink: (link) => other.add(link.href),
      );
      await _tap(tester, find.text('Review'));
      final b = session.reading.browser;
      expect(b.canGoBack, isFalse);
      await b.follow('#DET');
      await tester.pumpAndSettle();
      expect(b.canGoBack, isTrue);
      expect(await b.back(), isTrue);
      await tester.pumpAndSettle();
      expect(b.canGoForward, isTrue);
      await b.follow('../notes/plan.md#goals');
      expect(external.single.$1, endsWith('notes/plan.md'));
      expect(external.single.$2, 'goals');
      await b.follow('https://example.com');
      expect(other, ['https://example.com']);
    });
  });

  group('team round', () {
    Future<SpecDocument> merged() async {
      final base = await _controller();
      addTearDown(base.dispose);
      Future<SpecReviewedCopy<SpecDocument>> copy(
        String id,
        String tail,
      ) async {
        final c = await _controller();
        addTearDown(c.dispose);
        c.setContent('DEMO/MIX/tail', tail);
        return SpecReviewedCopy(
          memberId: id,
          displayName: id,
          role: 'reviewer',
          document: SpecDocumentYaml.decode(
            _yamlOf(c.document),
            _tree,
          ).document,
        );
      }

      return mergeReviews(
        base.document,
        [await copy('alice', 'Tail A.'), await copy('bob', 'Tail B.')],
        SpecReviewMergeOptions(
          team: const [
            SpecReviewMember(
              memberId: 'alice',
              displayName: 'Alice',
              role: 'r',
            ),
            SpecReviewMember(memberId: 'bob', displayName: 'Bob', role: 'r'),
          ],
          date: '2026-11-07',
          author: 'alice',
          model: _model,
        ),
      ).merged;
    }

    testWidgets('FE-8: the merged document\'s conflict is decided in the '
        'reading view (the chosen text written in, the block removed)', (
      tester,
    ) async {
      final c = await _controller();
      addTearDown(c.dispose);
      await c.loadDocSpecsText(_yamlOf(await merged()));
      expect(c.document.content('DEMO/MIX/tail'), contains('X-1'));
      await _pump(tester, c);
      await _tap(tester, find.text('Review'));
      await _tap(tester, _key('md-conflict-choice-X-1-a'));
      await _tap(tester, _key('md-team.decideButton-X-1'));
      expect(c.document.content('DEMO/MIX/tail'), 'Tail A.');
    });

    test('FE-9: through the review API the decision is written on its line '
        'and the round applied with the runtime', () async {
      final c = await _controller();
      addTearDown(c.dispose);
      await c.loadDocSpecsText(_yamlOf(await merged()));
      final review = SpecDocumentReview(c, clock: () => _now);
      review.decideConflict('X-1', const MdConflictChoice.letter('b'));
      expect(
        c.document.content('DEMO/MIX/tail'),
        contains('**Decision:** (b)'),
      );
      review.applyRound();
      expect(c.document.content('DEMO/MIX/tail'), 'Tail B.');
      expect(review.list(), isEmpty);
    });
  });

  group('navigation contract', () {
    testWidgets('FE-10: reveal a section, the reading position follows, '
        'changed after every edit and decision', (tester) async {
      final c = await _controller();
      addTearDown(c.dispose);
      final session = await _pump(tester, c);
      var changes = 0;
      final sub = session.changed.listen((_) => changes++);
      addTearDown(sub.cancel);
      await _tap(tester, find.text('Review'));
      // The reveal completes once the view has laid the section out.
      final revealed = session.reveal('DEMO/MIX');
      await tester.pumpAndSettle();
      expect(await revealed, isTrue);
      expect(
        session.reading.browser.revealed.value?.kind,
        MdBrowserItemKind.heading,
      );
      expect(
        session.reading.pathAtShownLine(
          session.reading.browser.revealed.value!.line,
        ),
        'DEMO/MIX',
      );
      session.review.applyMark(path: 'DEMO/SUM', index: 0, accept: true);
      await tester.pumpAndSettle();
      expect(changes, greaterThan(0));
    });
  });

  group('read only and external documents', () {
    test('FE-11: a read-only document takes nothing typed in review; its '
        'marks stay decidable', () async {
      final c = await _controller();
      addTearDown(c.dispose);
      final r = SpecReadingController(controller: c, clock: () => _now);
      addTearDown(r.dispose);
      expect(r.browser.readOnly, isFalse);
      c.readOnly.value = true;
      expect(r.browser.readOnly, isTrue);
      final review = SpecDocumentReview(c, author: 'bea', clock: () => _now);
      expect(
        () => review.setAnswer('BQ-90', '(a)'),
        throwsA(isA<SpecDocumentReadOnlyError>()),
      );
      final q = r.browser.document.annotations.firstWhere(
        (a) => a.kind == SpecReviewAnnotationKind.question,
      );
      final answered = await r.browser.answer(
        MdBrowserTarget(MdBrowserItemKind.question, q.line),
        '(a)',
      );
      expect(answered.ok, isFalse);
      // A mark decided in the reading view and through the review API.
      final mark = MdBrowserTarget.forAnnotations(
        r.browser.document.annotations,
      ).firstWhere((t) => t.kind == MdBrowserItemKind.mark);
      expect(
        (await r.browser.decideMark(mark, MdMarkAction.accept)).ok,
        isTrue,
      );
      review.applyMark(
        path: 'DEMO/DET',
        field: 'owner',
        index: 0,
        accept: true,
      );
      expect(c.document.formField('DEMO/DET', 'owner'), 'Bob Smith');
    });

    testWidgets('FE-12: an external Markdown document opens in the MD '
        'Browser component in a window of its own, resolved against the '
        'document\'s folder', (tester) async {
      final c = await _controller({
        'content': {'DEMO/SUM': 'See [the plan](../notes/plan.md).'},
      });
      addTearDown(c.dispose);
      final read = <String>[];
      tester.view.physicalSize = const Size(1400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecDocumentPane(
              controller: c,
              documentFolder: '/work/specs',
              markdownLoader: (path) async {
                read.add(path);
                return '# The plan\n\nGoals.';
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Review'));
      await tester.tap(
        find.textContaining('the plan', findRichText: true).last,
      );
      await tester.pumpAndSettle();
      expect(read, ['/work/notes/plan.md']);
      expect(_key('spec-markdown-window'), findsOneWidget);
      expect(find.text('plan.md'), findsOneWidget);
      expect(find.textContaining('Goals.', findRichText: true), findsWidgets);
    });
  });
}
