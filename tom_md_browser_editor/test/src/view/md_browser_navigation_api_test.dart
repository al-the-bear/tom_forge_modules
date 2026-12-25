// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The navigation API (Webwork OR-19 (a)): reveal scrolls to every item kind
/// (heading, question, comment, mark, conflict block), addressed by the
/// runtime's position, and highlights it; the reading position follows the
/// heading in view; `changed` fires when the text changes.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

/// A long document: filler before and after the review fixture's items, so
/// every reveal has to scroll.
String _padded(String body) {
  final filler = [
    for (var i = 1; i <= 40; i++) 'Filler paragraph $i of the document.\n',
  ].join('\n');
  return '# Top\n\n$filler\n$body\n## Tail\n\n$filler';
}

/// Whether [finder]'s widget is inside the view's visible area.
bool _visible(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final view = tester.getRect(find.byType(MdBrowserView));
  return rect.top >= view.top - 1 && rect.top < view.bottom;
}

void main() {
  testWidgets('NAV-1: reveal scrolls to and highlights every item kind the '
      'runtime lists, by its position', (tester) async {
    final text =
        '${_padded(fixtureText('team_round_merged'))}\n'
        '${fixtureText('review_notation')}';
    final c = browserController(
      text: text,
      team: fixtureTeam('team_round_merged'),
    );
    addTearDown(c.dispose);
    final view = await pumpBrowser(tester, c, size: const Size(800, 500));
    final targets = MdBrowserTarget.forAnnotations(mdBrowserAnnotations(text));
    final kinds = targets.map((t) => t.kind).toSet();
    expect(kinds, {
      MdBrowserItemKind.mark,
      MdBrowserItemKind.question,
      MdBrowserItemKind.comment,
      MdBrowserItemKind.conflict,
    });
    for (final t in [...targets, c.document.headings[3].target]) {
      // From the top each time, so each reveal scrolls.
      view.currentState!.scrollController.jumpTo(0);
      await tester.pump();
      final done = c.reveal(t);
      await tester.pumpAndSettle();
      expect(await done, isTrue, reason: '$t');
      expect(c.revealed.value, t, reason: '$t');
      expect(view.currentState!.highlighted, t);
      final block = c.document.blocks[c.document.locate(t)!.$1];
      final finder = find.byWidgetPredicate(
        (w) =>
            w.key is GlobalKey &&
            (w.key as GlobalKey).currentContext != null &&
            w.runtimeType.toString() == '_BlockWidget' &&
            (w as dynamic).block == block,
      );
      expect(_visible(tester, finder), isTrue, reason: 'block of $t in view');
    }
    // The highlight ends.
    await tester.pump(const Duration(seconds: 3));
    expect(c.revealed.value, isNull);
  });

  testWidgets('NAV-2: an item the document does not have is not revealed', (
    tester,
  ) async {
    final c = browserController(text: fixtureText('review_notation'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c);
    final done = c.reveal(const MdBrowserTarget(MdBrowserItemKind.question, 1));
    await tester.pumpAndSettle();
    expect(await done, isFalse);
    final mark = c.reveal(const MdBrowserTarget(MdBrowserItemKind.mark, 4, 9));
    await tester.pumpAndSettle();
    expect(await mark, isFalse);
    expect(c.revealed.value, isNull);
  });

  testWidgets('NAV-3: a controller no view shows answers false', (
    tester,
  ) async {
    final c = browserController(text: '# A');
    addTearDown(c.dispose);
    expect(await c.reveal(const MdBrowserTarget.heading(0)), isFalse);
  });

  testWidgets('NAV-4: the reading position is the heading in view, reported '
      'as the reader scrolls', (tester) async {
    final c = browserController(text: fixtureText('large_som_document'));
    addTearDown(c.dispose);
    final view = await pumpBrowser(tester, c, size: const Size(900, 600));
    final seen = <MdBrowserHeading?>[];
    c.readingPosition.addListener(() => seen.add(c.readingPosition.value));
    expect(c.readingPosition.value?.id, 'SBP');
    final heading = c.document.headings.firstWhere((h) => h.id == 'GOALS');
    // Revealing a heading scrolls; the heading in view follows.
    unawaited(c.reveal(heading.target));
    await tester.pumpAndSettle();
    final at = c.readingPosition.value!;
    expect(at.line, lessThanOrEqualTo(heading.line));
    // Scrolling by hand to the top: the first heading again.
    view.currentState!.scrollController.jumpTo(0);
    await tester.pumpAndSettle();
    expect(c.readingPosition.value?.id, 'SBP');
    expect(seen, isNotEmpty);
  });

  testWidgets('NAV-5: a reveal far into a long document reaches the block '
      'that was not built yet', (tester) async {
    final c = browserController(text: fixtureText('large_som_document'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(900, 600));
    final last = c.document.headings.last;
    final done = c.reveal(last.target);
    await tester.pumpAndSettle();
    expect(await done, isTrue);
    expect(find.byKey(ValueKey('md-heading-id-${last.id}')), findsOneWidget);
    expect(
      _visible(tester, find.byKey(ValueKey('md-heading-id-${last.id}'))),
      isTrue,
    );
    // At the end of the document the last heading in view is the one read.
    expect(c.readingPosition.value?.line, last.line);
  });

  testWidgets('NAV-6: changed fires with the document when the text changes, '
      'not when it is the same', (tester) async {
    final c = browserController(text: '# One\n');
    addTearDown(c.dispose);
    await pumpBrowser(tester, c);
    final changes = <MdBrowserDocument>[];
    final sub = c.changed.listen(changes.add);
    addTearDown(sub.cancel);
    c.setText('# One\n');
    await tester.pump();
    expect(changes, isEmpty);
    c.setText('# One\n\n> **❓ Q-1 — T:** x?\n>\n> **Answer:**\n');
    await tester.pumpAndSettle();
    expect(changes.single.annotations.single.id, 'Q-1');
    expect(find.byKey(const ValueKey('md-question-Q-1')), findsOneWidget);
  });
}
