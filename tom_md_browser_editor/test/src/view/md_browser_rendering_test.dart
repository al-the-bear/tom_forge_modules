// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// What the view draws: the review notation's blocks and chips, mermaid
/// diagrams of each type drawn natively (the source on request), math, code
/// with its copy button, and the grades of its interactive elements.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

class _Grades implements TomAuthorizationAdapter {
  _Grades(this.grades);
  final Map<String, TomAuthState> grades;
  @override
  TomAuthState resolveAuth(String path) => grades[path] ?? TomAuthState.full;
}

void main() {
  testWidgets('REN-1: a question shows its options, the recommended one '
      'starred, the chosen one checked, its answer and a proposed answer', (
    tester,
  ) async {
    final c = browserController(text: fixtureText('review_notation'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(900, 1600));
    Icon icon(String key) => tester.widget<Icon>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Icon),
      ),
    );
    expect(icon('md-option-Q-1-a').icon, Icons.star);
    expect(icon('md-option-Q-1-b').icon, Icons.radio_button_unchecked);
    expect(icon('md-option-Q-2-a').icon, Icons.check_circle);
    expect(
      icon('md-option-Q-2-b').icon,
      Icons.star,
      reason: '*Recommendation:* (b)',
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('md-answer-Q-1')),
        matching: find.text('Not answered yet'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('half up, as the ledger does', findRichText: true),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('md-proposal-Q-2')), findsOneWidget);
    expect(
      find.textContaining(
        'Proposed answer (agent, 2026-11-06):',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('md-comment-C-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('md-chip-alice')), findsWidgets);
  });

  testWidgets('REN-2: a merged round: chips named by the team (a guest '
      'marked), votes, the conflict with its alternatives and members', (
    tester,
  ) async {
    final c = browserController(
      text: fixtureText('team_round_merged'),
      team: fixtureTeam('team_round_merged'),
    );
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(900, 1600));
    expect(find.text('Erin Ops (guest)'), findsNWidgets(2));
    expect(find.text('✓ Alice Owner'), findsOneWidget);
    final conflict = find.byKey(const ValueKey('md-conflict-X-1'));
    expect(
      find.descendant(of: conflict, matching: find.text('Alice Owner')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: conflict, matching: find.text('Not decided yet')),
      findsOneWidget,
    );
    expect(
      find.textContaining('The limit is 300 EUR.', findRichText: true),
      findsOneWidget,
    );
    // No team: the ids.
    c.team = null;
    await tester.pumpAndSettle();
    expect(find.text('erin'), findsNWidgets(2));
  });

  testWidgets('REN-3: mermaid diagrams are drawn natively, each type; the '
      'source on request; a type not drawn shows its source with a note', (
    tester,
  ) async {
    final c = browserController(text: fixtureText('diagrams_math'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(1000, 4000));
    expect(
      find.byKey(const ValueKey('md-mermaid-flowchart')),
      findsNWidgets(2),
      reason: 'flowchart and state',
    );
    expect(find.byKey(const ValueKey('md-mermaid-sequence')), findsOneWidget);
    expect(find.byKey(const ValueKey('md-mermaid-pie')), findsOneWidget);
    for (final type in ['class', 'er', 'gantt']) {
      expect(
        find.byKey(ValueKey('md-mermaid-$type')),
        findsOneWidget,
        reason: type,
      );
    }
    expect(
      find.text('Mermaid journey diagrams are shown as their source.'),
      findsOneWidget,
    );
    expect(find.textContaining('title A day'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('md-mermaid-toggle')).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('A[Start] --> B{Valid?}'), findsOneWidget);
    expect(find.byKey(const ValueKey('md-mermaid-flowchart')), findsOneWidget);
  });

  testWidgets('REN-4: inline and display math are drawn; money is text', (
    tester,
  ) async {
    final c = browserController(text: fixtureText('diagrams_math'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(1000, 4000));
    final maths = tester.widgetList<Math>(find.byType(Math)).toList();
    expect(maths.map((m) => m.mathStyle), [MathStyle.text, MathStyle.display]);
    expect(maths.every((m) => m.parseError == null), isTrue);
    expect(
      find.textContaining(r'like $5 and $6 is text', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('REN-5: the copy button of code follows its grade: hidden at '
      'none, inactive at read, active at full', (tester) async {
    addTearDown(() => TomAuthorization.adapter = null);
    final c = browserController(
      text: '```dart\nvoid main() {}\n```\n\n```mermaid\ngraph TD\nA-->B\n```',
    );
    addTearDown(c.dispose);
    for (final (grade, shown, active) in [
      (TomAuthState.none, false, false),
      (TomAuthState.read, true, false),
      (TomAuthState.full, true, true),
    ]) {
      TomAuthorization.adapter = _Grades({
        'tom_md_browser_editor.code.copyIconButton': grade,
        'tom_md_browser_editor.diagrams.sourceIconButton': grade,
      });
      await pumpBrowser(tester, c);
      final copy = find.byTooltip('Copy the code');
      expect(copy, shown ? findsOneWidget : findsNothing, reason: '$grade');
      final source = find.byTooltip("Show the diagram's source");
      expect(source, shown ? findsOneWidget : findsNothing, reason: '$grade');
      if (shown) {
        expect(
          tester
                  .widget<IconButton>(
                    find.ancestor(of: copy, matching: find.byType(IconButton)),
                  )
                  .onPressed !=
              null,
          active,
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'REN-6: the toolbar goes back and forward and switches live mode',
    (tester) async {
      final files = {'/a.md': '# A\n\n[to B](b.md)', '/b.md': '# B'};
      final c = browserController(
        text: files['/a.md']!,
        path: '/a.md',
        loader: (p) async => files[p]!,
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: [MdBrowserToolbar(controller: c)]),
            body: MdBrowserView(controller: c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final back = find.byTooltip('Back');
      IconButton button(Finder f) => tester.widget<IconButton>(
        find.ancestor(of: f, matching: find.byType(IconButton)),
      );
      expect(button(back).onPressed, isNull);
      await c.follow('b.md');
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(c.path, '/a.md');
      await tester.tap(find.byTooltip('Forward'));
      await tester.pumpAndSettle();
      expect(c.path, '/b.md');
      await tester.tap(
        find.byTooltip('Follow the end of the file as it grows'),
      );
      await tester.pump();
      expect(c.liveMode, isTrue);
    },
  );
}
