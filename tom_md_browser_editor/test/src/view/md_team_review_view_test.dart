// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The consolidation of a merged team round in the view (SOM §11.9.8): the
/// round two members and a guest returned (test/fixtures/md_team_review/,
/// merged by the runtime from fixture copies), its state and merge report
/// read from the review's files, the members' legend and filter, the
/// counter and Next unresolved, the conflicts decided from their bar — the
/// results equal to what the extension's MD Browser wrote for the same
/// choices (test/fixtures/md_browser_edits/round_consolidation.replay.json)
/// — and the team answers prefilled.
library;

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _review = 'test/fixtures/md_team_review/reviews/limits';
const _doc = '/s/reviews/limits/round-1/consolidated/limits.md';
const _clock = '2026-11-20T09:30+01:00';

/// The extension's file after each step of the consolidation replay.
List<String> _extension() => [
  for (final s
      in (jsonDecode(
                File(
                  'test/fixtures/md_browser_edits/round_consolidation.replay.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>)['steps']
          as List)
    (s as Map<String, dynamic>)['text'] as String,
];

/// The review folder's files under `/s/reviews/limits/`.
Map<String, String> _files() => {
  for (final f in Directory(
    _review,
  ).listSync(recursive: true).whereType<File>())
    '/s/reviews/limits${f.path.substring(_review.length)}': f
        .readAsStringSync(),
};

Future<(MdBrowserController, MdBrowserMemoryStore)> _pump(
  WidgetTester tester, {
  double width = 1100,
}) async {
  final store = MdBrowserMemoryStore(_files());
  final c = browserController(
    text: store.files[_doc]!,
    path: _doc,
    store: store,
    author: 'alice',
    clock: () => _clock,
  );
  addTearDown(c.dispose);
  await tester.runAsync(c.loadReviewRound);
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            MdTeamReviewBar(controller: c),
            Expanded(child: MdBrowserView(controller: c)),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (c, store);
}

Finder _key(String k) => find.byKey(ValueKey(k));

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, [String? text]) async {
  if (text != null) {
    await tester.enterText(_key('md-inline-editor-text'), text);
  }
  await _tap(tester, _key('md-inline-editor-save'));
}

String _field(WidgetTester tester) =>
    tester.widget<TextField>(_key('md-inline-editor-text')).controller!.text;

void main() {
  group('the round', () {
    test('TRV-1: read from the review\'s files (D39 §11.2) and from an '
        'earlier round folder', () async {
      final files = _files();
      final round = await MdReviewRound.read(_doc, (p) async => files[p]);
      expect(round!.reviewName, 'limits');
      expect(round.round, 1);
      expect(round.coordinator, 'alice');
      expect(round.earlierLayout, isFalse);
      expect(round.sent, {
        'alice': '2026-11-05',
        'bob': '2026-11-05',
        'erin': '2026-11-05',
      });
      expect(round.returned, ['alice', 'bob', 'erin']);
      expect(round.report!.conflicts, ['X-1', 'X-2', 'X-3', 'X-4']);
      expect(
        [for (final m in round.team.members) (m.id, m.guest)],
        [('alice', false), ('bob', false), ('erin', true)],
      );
      expect(round.state(openConflicts: 4), MdRoundState.consolidating);
      expect(round.state(openConflicts: 0), MdRoundState.consolidated);

      const dir = 'test/fixtures/md_browser_edits/round_consolidation';
      final earlier = await MdReviewRound.read('$dir/merged/limits.md', (
        p,
      ) async {
        final f = File(p);
        return f.existsSync() ? f.readAsStringSync() : null;
      });
      expect(earlier!.earlierLayout, isTrue);
      expect(earlier.round, isNull);
      expect(earlier.returned, ['alice', 'bob', 'erin']);
      expect(earlier.report!.votes, 1);
      expect(earlier.report!.guestQuestions, 1);
      expect(
        await MdReviewRound.read('/s/elsewhere/limits.md', (p) async => null),
        isNull,
      );
    });
  });

  group('the bar', () {
    testWidgets('TRV-2: the round\'s state and report, the members\' legend '
        'in their colours, what is left to decide', (tester) async {
      final (c, _) = await _pump(tester);
      expect(
        _textOf(tester, 'md-team-round'),
        'Round 1 — copies returned: 3 of 3 — consolidating',
      );
      expect(
        _textOf(tester, 'md-team-report'),
        'Merge report — conflicts 4 · votes 1 · unanimous 0 · answers 2 · '
        'comments 1 · additions 0 · guest questions 1',
      );
      expect(find.text('Alice Owner'), findsWidgets);
      expect(find.text('Erin Ops (guest)'), findsWidgets);
      expect(_textOf(tester, 'md-team-unresolved'), '4 ⚖ · 3 ? · 2 ±');
      final unresolved = c.unresolved();
      expect(
        (unresolved.conflicts, unresolved.questions, unresolved.changes),
        (4, 3, 2),
      );
      // Erin made a change: Accept and Reject of hers in the legend.
      expect(_key('md-team-accept-erin'), findsOneWidget);
      expect(_key('md-team-accept-bob'), findsNothing);
    });

    testWidgets('TRV-3: a member\'s chip shows only theirs, the others '
        'dimmed; Everyone shows all again', (tester) async {
      final (c, _) = await _pump(tester);
      int dimmed() => tester
          .widgetList<Opacity>(find.byType(Opacity))
          .where((o) => o.opacity < 0.5)
          .length;
      expect(dimmed(), 0);
      await _tap(tester, _key('md-team-member-bob'));
      expect(c.teamFilter, 'bob');
      // Alice's alternatives, Erin's and Alice's answers: dimmed; Bob's comment not.
      expect(dimmed(), greaterThan(0));
      expect(
        find.ancestor(
          of: _key('md-comment-C-1'),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity < 0.5,
          ),
        ),
        findsNothing,
      );
      await _tap(tester, _key('md-team-everyone'));
      expect(c.teamFilter, isNull);
      expect(dimmed(), 0);
    });

    testWidgets('TRV-4: Next unresolved goes from one to the next; a '
        'member\'s changes are decided from the legend', (tester) async {
      final (c, store) = await _pump(tester);
      final seen = <MdBrowserTarget>[];
      for (var k = 0; k < 4; k++) {
        await _tap(tester, _key('md-team-next-unresolved'));
        seen.add(c.revealed.value!);
      }
      expect(
        [for (final t in seen) t.kind],
        [
          MdBrowserItemKind.mark,
          MdBrowserItemKind.conflict,
          MdBrowserItemKind.conflict,
          MdBrowserItemKind.conflict,
        ],
      );
      expect(
        seen.map((t) => t.line).toList(),
        orderedEquals([...seen.map((t) => t.line)]..sort()),
      );
      await _tap(tester, _key('md-team-accept-erin'));
      expect(store.files[_doc], contains('More, revised, text here.'));
      expect(_textOf(tester, 'md-team-unresolved'), '4 ⚖ · 3 ? · 1 ±');
    });
  });

  group('consolidating', () {
    testWidgets('TRV-5: the conflicts decided from their bar — an '
        'alternative, the base, a rewrite, kept open — write what the '
        'extension wrote', (tester) async {
      final (_, store) = await _pump(tester);
      final want = _extension();
      await _tap(tester, _key('md-conflict-choice-X-1-a'));
      await _tap(tester, _key('md-team.decideButton-X-1'));
      expect(store.files[_doc], want[0]);
      await _tap(tester, _key('md-conflict-choice-X-2-base'));
      await _tap(tester, _key('md-team.decideButton-X-2'));
      expect(store.files[_doc], want[1]);
      // Rewrite… starts from the chosen text.
      await _tap(tester, _key('md-conflict-choice-X-3-b'));
      await _tap(tester, _key('md-team.rewriteButton-X-3'));
      expect(_field(tester), 'Returns are accepted for 45 days.');
      await _save(tester, 'Returns are accepted for 40 days.');
      expect(store.files[_doc], want[2]);
      // Keep open… starts from the positions, by name.
      await _tap(tester, _key('md-team.keepOpenButton-X-4'));
      expect(
        _field(tester),
        'open: Alice Owner (a) Payments are due in 10 days.; '
        'Bob Dev (b) Payments are due in 20 days.',
      );
      await _save(tester);
      expect(store.files[_doc], want[3]);
      expect(_textOf(tester, 'md-team-unresolved'), '1 ⚖ · 3 ? · 2 ±');
    });

    testWidgets('TRV-6: the team answer opens with the option most members '
        'chose; Keep open with the members\' positions', (tester) async {
      final (c, store) = await _pump(tester);
      final want = _extension();
      // The text before the team answers: the conflicts decided.
      store.files[_doc] = want[3];
      c.setText(want[3]);
      await tester.pumpAndSettle();
      await _tap(tester, _key('md-answer-Q-1'));
      expect(_field(tester), '(b)');
      await _save(tester);
      expect(store.files[_doc], want[4]);
      final keep = find.descendant(
        of: _key('md-question-item-Q-2'),
        matching: _key('md-action-team.keepOpenIconButton'),
      );
      await _tap(tester, keep);
      expect(
        _field(tester),
        'open: Alice Owner (a); Bob Dev (b) the portal is newer',
      );
      await _save(tester);
      expect(store.files[_doc], want[5]);
    });
  });

  testWidgets('TRV-G: the consolidation view', (tester) async {
    await _pump(tester, width: 900);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('../../goldens/team_review_consolidation.png'),
    );
  });
}
