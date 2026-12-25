// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Link navigation: a tapped link to a Markdown document shows it, back and
/// forward return to each document where the reader was, an anchor scrolls
/// in the document, a section reference goes to its section, any other link
/// goes to the host; live mode follows a growing file until the reader
/// scrolls up.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

String _long(String title, {String links = ''}) => [
  '# $title',
  '',
  links,
  '',
  for (var i = 1; i <= 30; i++) ...['## Part $i of $title', '', 'Text $i.', ''],
].join('\n');

void main() {
  final files = {
    '/docs/a.md': _long(
      'A',
      links: 'See [the B document](b.md) and [part 20](#part-20-of-a).',
    ),
    '/docs/b.md': _long(
      'B',
      links:
          'Back to [A](a.md#part-5-of-a), [a URL](https://example.com), [code](lib/x.dart#L20), [a todo](todo:abc1).',
    ),
  };
  Future<String> load(String path) async =>
      files[path] ?? (throw StateError('no file $path'));

  testWidgets('LNK-1: a tapped link to a Markdown document shows it; back and '
      'forward return to each document at the reading position', (
    tester,
  ) async {
    final c = browserController(
      text: files['/docs/a.md']!,
      path: '/docs/a.md',
      loader: load,
    );
    addTearDown(c.dispose);
    final view = await pumpBrowser(tester, c, size: const Size(800, 500));
    final scroll = view.currentState!.scrollController;
    // Read on in A, then go back up to its link.
    scroll.jumpTo(700);
    await tester.pumpAndSettle();
    final readA = c.readingPosition.value!;
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    scroll.jumpTo(700);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(c.canGoBack, isFalse);
    // The link is near the top: scroll there, tap it.
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    final atA = scroll.offset;
    await tester.tapOnText(find.textRange.ofSubstring('the B document'));
    await tester.pumpAndSettle();
    expect(c.path, '/docs/b.md');
    expect(c.document.headings.first.text, 'B');
    expect(c.canGoBack, isTrue);
    // Read on in B.
    scroll.jumpTo(900);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    final readB = c.readingPosition.value!;
    expect(await c.back(), isTrue);
    await tester.pumpAndSettle();
    expect(c.path, '/docs/a.md');
    expect(scroll.offset, closeTo(atA, 1));
    expect(c.canGoForward, isTrue);
    expect(await c.forward(), isTrue);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(c.path, '/docs/b.md');
    expect(scroll.offset, closeTo(900, 1));
    expect(c.readingPosition.value, readB);
    expect(readA.text, isNot(readB.text));
  });

  testWidgets('LNK-2: an anchor link scrolls to its heading in the document; '
      'a link with an anchor to another document opens it there', (
    tester,
  ) async {
    final c = browserController(
      text: files['/docs/a.md']!,
      path: '/docs/a.md',
      loader: load,
    );
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(800, 500));
    await tester.tapOnText(find.textRange.ofSubstring('part 20'));
    await tester.pumpAndSettle();
    expect(c.path, '/docs/a.md');
    expect(
      c.revealed.value,
      c.document.headingWithAnchor('part-20-of-a')!.target,
    );
    await c.follow('b.md');
    await tester.pumpAndSettle();
    unawaited(c.follow('a.md#part-5-of-a'));
    await tester.pumpAndSettle();
    expect(c.path, '/docs/a.md');
    expect(
      c.revealed.value?.line,
      c.document.headingWithAnchor('part-5-of-a')!.line,
    );
    expect(c.readingPosition.value?.text, 'Part 5 of A');
  });

  testWidgets('LNK-3: links the browser does not follow go to the host', (
    tester,
  ) async {
    final handed = <MdBrowserLink>[];
    final c = browserController(
      text: files['/docs/b.md']!,
      path: '/docs/b.md',
      loader: load,
      onLink: handed.add,
    );
    addTearDown(c.dispose);
    await pumpBrowser(tester, c);
    await tester.tapOnText(find.textRange.ofSubstring('a URL'));
    await tester.tapOnText(find.textRange.ofSubstring('code'));
    await tester.tapOnText(find.textRange.ofSubstring('a todo'));
    await c.follow('missing.md');
    await tester.pumpAndSettle();
    expect(handed.map((l) => l.action), [
      MdLinkAction.openExternal,
      MdLinkAction.openOther,
      MdLinkAction.openOther,
      MdLinkAction.error,
    ]);
    expect(handed[1].path, '/docs/lib/x.dart');
    expect(handed[1].line, 20);
    expect(handed[2].reference, 'todo:abc1');
    expect(c.path, '/docs/b.md', reason: 'nothing else was shown');
  });

  testWidgets('LNK-4: a section reference in the text goes to its section', (
    tester,
  ) async {
    final c = browserController(text: fixtureText('large_som_document'));
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(900, 600));
    final target = c.document.headings.firstWhere(
      (h) => h.id == 'TERQ-REQU-CONFIRM-LATENCY',
    );
    // The first plain-text reference to it.
    final ref = c.document.blocks
        .expand((b) => c.document.sectionRefs(b.text).map((r) => (b, r)))
        .firstWhere((x) => x.$2.line == target.line);
    unawaited(
      c.reveal(
        MdBrowserTarget.heading(
          c.document.headings.lastWhere((h) => h.line <= ref.$1.startLine).line,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapOnText(
      find.textRange.ofSubstring('TERQ-REQU-CONFIRM-LATENCY').first,
    );
    await tester.pumpAndSettle();
    expect(c.revealed.value, target.target);
  });

  testWidgets('LIVE-1: live mode keeps the end in view while the file grows, '
      'until the reader scrolls up', (tester) async {
    var text = _long('Log');
    final c = browserController(text: text, liveMode: true);
    addTearDown(c.dispose);
    final view = await pumpBrowser(tester, c, size: const Size(800, 400));
    final scroll = view.currentState!.scrollController;
    expect(scroll.offset, scroll.position.maxScrollExtent);
    for (var i = 0; i < 3; i++) {
      text = '$text\n\nLine appended $i.\n';
      c.setText(text);
      await tester.pumpAndSettle();
      expect(
        scroll.offset,
        scroll.position.maxScrollExtent,
        reason: 'append $i',
      );
      expect(find.textContaining('Line appended $i'), findsOneWidget);
    }
    // The reader scrolls up: the view stays where they are.
    await tester.drag(find.byType(MdBrowserView), const Offset(0, 300));
    await tester.pumpAndSettle();
    final at = scroll.offset;
    c.setText('$text\n\nMore.\n');
    await tester.pumpAndSettle();
    expect(scroll.offset, at);
    // Back at the end, it follows again.
    await tester.drag(find.byType(MdBrowserView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    c.setText('$text\n\nMore.\n\nEven more.\n');
    await tester.pumpAndSettle();
    expect(scroll.offset, scroll.position.maxScrollExtent);
    // Off: nothing moves.
    c.liveMode = false;
    final still = scroll.offset;
    c.setText('$text\n\nMore.\n\nEven more.\n\nAnd more.\n');
    await tester.pumpAndSettle();
    expect(scroll.offset, still);
  });
}
