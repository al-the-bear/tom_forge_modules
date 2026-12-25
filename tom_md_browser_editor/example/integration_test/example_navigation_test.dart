// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The example on a real platform (desktop, web, iOS, Android): the outline
/// and the review-item list drive the browser (a tap reveals the item), the
/// outline follows the heading being read, a link opens another document
/// and back and forward return to each where the reader was.
///
/// Desktop and mobile: `flutter test integration_test -d <device>`. The web:
/// `flutter drive --driver=test_driver/integration_test.dart
/// --target=integration_test/example_navigation_test.dart -d web-server
/// --browser-name=chrome --headless` with chromedriver on port 4444.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_md_browser_editor_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('MBX-1: links, back and forward, the outline and the item '
      'list drive the browser', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await installExampleTexts();
    final c = await openExample();
    await tester.pumpWidget(MdBrowserExampleApp(controller: c));
    await tester.pumpAndSettle();
    expect(c.path, '/assets/docs/index.md');
    // A link to a document.
    await tester.tapOnText(find.textRange.ofSubstring('The review notation'));
    await tester.pumpAndSettle();
    expect(c.path, '/assets/docs/review_notation.md');
    // The item list: every item of the document, each revealed on a tap.
    final items = find.descendant(
      of: find.byKey(const ValueKey('example-items')),
      matching: find.byType(ListTile),
    );
    expect(items, findsNWidgets(9));
    await tester.tap(items.at(6)); // a comment
    await tester.pumpAndSettle();
    expect(c.revealed.value?.kind, MdBrowserItemKind.comment);
    await tester.tap(items.last); // the last question
    await tester.pumpAndSettle();
    expect(c.revealed.value?.kind, MdBrowserItemKind.question);
    // The outline: a heading revealed, and marked as the one being read.
    final comments = c.document.headings.firstWhere(
      (h) => h.text == 'Comments',
    );
    final entry = find.byKey(ValueKey('outline-${comments.line}'));
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(c.readingPosition.value?.text, 'Comments');
    final tile = tester.widget<ListTile>(entry);
    expect(tile.selected, isTrue);
    // Back to the index, forward to where the reader was.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(c.path, '/assets/docs/index.md');
    await tester.tap(find.byTooltip('Forward'));
    await tester.pumpAndSettle();
    expect(c.path, '/assets/docs/review_notation.md');
    expect(c.readingPosition.value?.text, 'Comments');
    // A merged round with the team's chips, and diagrams drawn natively.
    await c.follow('team_round_merged.md');
    await tester.pumpAndSettle();
    expect(find.text('Erin Ops (guest)'), findsWidgets);
    await c.follow('diagrams_math.md');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('md-mermaid-flowchart')), findsWidgets);
  });

  testWidgets('MBX-2: an answer typed, a comment added and a mark decided '
      'are written into the document', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await installExampleTexts();
    final c = await openExample();
    await tester.pumpWidget(MdBrowserExampleApp(controller: c));
    await tester.pumpAndSettle();
    await c.follow('review_edits.md');
    await tester.pumpAndSettle();
    final store = c.store! as MdBrowserMemoryStore;
    String file() => store.files['/assets/docs/review_edits.md']!;
    // The answer field.
    await tester.tap(find.byKey(const ValueKey('md-answer-Q-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('md-inline-editor-text')),
      '(b) also CHF',
    );
    await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
    await tester.pumpAndSettle();
    expect(file(), contains('(b) also CHF'));
    // A comment after a block, from the selection's menu: a right click on
    // the desktop, a long press on a touch screen.
    final paragraph = find.descendant(
      of: find.byType(MdBrowserView),
      matching: find.textContaining(
        'Limits apply per order',
        findRichText: true,
      ),
    );
    final desktop = {
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }.contains(defaultTargetPlatform);
    if (desktop) {
      await tester.tapAt(
        tester.getCenter(paragraph.first),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
    } else {
      await tester.longPress(paragraph.first);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comment after this paragraph'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('md-inline-editor-text'));
    await tester.enterText(
      field,
      '${tester.widget<TextField>(field).controller!.text}Per day?',
    );
    await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
    await tester.pumpAndSettle();
    expect(file(), contains('> ⬆️ **C-3** (alice, '));
    // A mark's menu.
    await tester.tapOnText(
      find.textRange.ofSubstring(
        'by the old rule',
        descendentOf: find.byType(MdBrowserView),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('md-mark-menu-accept')));
    await tester.pumpAndSettle();
    expect(file(), isNot(contains('by the old rule')));
    expect(c.text, file());
  });
}
