// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Inline comments in the view: a passage selected with the mouse, the
/// keyboard or a touch gets a comment from the selection's menu (or
/// Ctrl+Alt+M); a selection crossing into another paragraph is cut to one
/// with a notice; the comment stands in the margin beside the paragraph
/// (below it when narrow) and is answered, resolved, opened again and
/// removed there; code refuses a comment.
library;

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _path = '/docs/inline.md';
const _clock = '2026-11-20T09:30+01:00';

Future<(MdBrowserController, MdBrowserMemoryStore)> _pump(
  WidgetTester tester, {
  String? text,
  double width = 1100,
  String author = 'alice',
}) async {
  final store = MdBrowserMemoryStore({
    _path:
        text ??
        File('test/fixtures/md_inline_comments/document.md').readAsStringSync(),
  });
  final c = browserController(
    text: store.files[_path]!,
    path: _path,
    store: store,
    author: author,
    clock: () => _clock,
  );
  addTearDown(c.dispose);
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: MdBrowserView(controller: c)),
    ),
  );
  await tester.pumpAndSettle();
  return (c, store);
}

/// The screen point at the start (or end) of [text] in the document.
Offset _at(WidgetTester tester, String text, {bool end = false}) {
  final range = find.textRange
      .ofSubstring(text, descendentOf: find.byType(MdBrowserView))
      .evaluate()
      .first;
  final boxes = range.renderObject.getBoxesForSelection(
    TextSelection(
      baseOffset: range.textRange.start,
      extentOffset: range.textRange.end,
    ),
  );
  final box = end ? boxes.last : boxes.first;
  final y = (box.top + box.bottom) / 2;
  return range.renderObject.localToGlobal(
    Offset(end ? box.right - 0.5 : box.left + 0.5, y),
  );
}

/// Selects from the start of [from] to the end of [to] with the mouse.
Future<void> _select(WidgetTester tester, String from, [String? to]) async {
  final gesture = await tester.startGesture(
    _at(tester, from),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump();
  await gesture.moveTo(_at(tester, to ?? from, end: true));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// The selection's menu (a right click on it), then [item].
Future<void> _menu(WidgetTester tester, String on, String item) async {
  await tester.tapAt(_at(tester, on), buttons: kSecondaryMouseButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(
    find.byKey(const ValueKey('md-inline-editor-text')),
    text,
  );
  await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
  await tester.pumpAndSettle();
}

Finder _card(int n) => find.byKey(ValueKey('md-inline-card-$n'));

Future<void> _cardAction(WidgetTester tester, String button) async {
  await tester.tap(
    find.descendant(
      of: _card(1).first,
      matching: find.byKey(ValueKey('md-action-inline.${button}IconButton')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('INL-1: a passage selected with the mouse is commented from the '
      'selection\'s menu; the comment stands beside the paragraph and is '
      'answered, resolved, opened again and removed there', (tester) async {
    final (c, store) = await _pump(tester);
    await _select(tester, 'applies', 'customer');
    await _menu(tester, 'applies', 'Comment');
    await _type(tester, 'Per customer or per account?');
    expect(
      store.files[_path],
      contains(
        'The order limit {== applies per customer ==}{>> Per customer or per '
        'account? <<}{@alice $_clock} and is',
      ),
    );
    expect(find.byKey(const ValueKey('md-inline-margin')), findsOneWidget);
    expect(_card(1), findsOneWidget);
    expect(find.byKey(const ValueKey('md-inline-badge-1')), findsOneWidget);
    // Answered in the margin.
    await _cardAction(tester, 'answer');
    await _type(tester, 'Per account.');
    expect(
      store.files[_path],
      contains(
        'account? <<}{@alice $_clock}{>> Per account. <<}{@alice $_clock}',
      ),
    );
    expect(
      find.descendant(of: _card(1), matching: find.text('Per account.')),
      findsOneWidget,
    );
    // Resolved: the highlight goes, the comment stays quoting it.
    await _cardAction(tester, 'resolve');
    expect(
      store.files[_path],
      contains(
        'applies per customer{>> [== applies per customer ==| resolved] Per '
        'customer or per account? <<}',
      ),
    );
    expect(find.byKey(const ValueKey('md-inline-resolved')), findsOneWidget);
    // Opened again, then removed with its answer.
    await _cardAction(tester, 'reopen');
    expect(store.files[_path], contains('{== applies per customer ==}'));
    await _cardAction(tester, 'remove');
    expect(
      store.files[_path],
      contains('The order limit applies per customer and is'),
    );
    expect(_card(1), findsNothing);
    expect(c.text, store.files[_path]);
  }, variant: mac);

  testWidgets('INL-2: Ctrl+Alt+M comments on the selection from the keyboard; '
      'a selection crossing into another paragraph is cut to the one it '
      'starts in, with a notice', (tester) async {
    final (_, store) = await _pump(tester);
    await _select(tester, 'checked every', 'A second');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'The selection crossed into another paragraph: the comment takes the '
        'part in this one.',
      ),
      findsOneWidget,
    );
    await _type(tester, 'Nightly is late.');
    expect(
      store.files[_path],
      contains(
        '{== checked every night by the ledger. ==}{>> Nightly is late. <<}',
      ),
    );
  }, variant: mac);

  testWidgets('INL-3: code refuses a comment; the reason is shown', (
    tester,
  ) async {
    final (_, store) = await _pump(tester);
    final before = store.files[_path];
    await _select(tester, 'code span text');
    await _menu(tester, 'code span text', 'Comment');
    await _type(tester, 'no');
    expect(
      find.text('Code takes no comment: comment on the paragraph instead.'),
      findsOneWidget,
    );
    expect(store.files[_path], before);
  }, variant: mac);

  testWidgets('INL-4: in a narrow view the comment stands below its '
      'paragraph', (tester) async {
    await _pump(
      tester,
      width: 500,
      text: '# T\n\nA {== passage ==}{>> why? <<}{@bob $_clock} here.\n',
    );
    expect(find.byKey(const ValueKey('md-inline-below')), findsOneWidget);
    expect(find.byKey(const ValueKey('md-inline-margin')), findsNothing);
    final text = tester.getRect(
      find.textContaining('passage', findRichText: true).first,
    );
    final card = tester.getRect(_card(1));
    expect(card.top, greaterThan(text.bottom - 1));
  }, variant: mac);

  testWidgets('INL-5: a touch selection (long press) offers Comment too', (
    tester,
  ) async {
    final (_, store) = await _pump(tester);
    await tester.longPressAt(_at(tester, 'ledger'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comment'));
    await tester.pumpAndSettle();
    await _type(tester, 'Which ledger?');
    expect(
      store.files[_path],
      contains('{== ledger ==}{>> Which ledger? <<}{@alice $_clock}'),
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('INL-6: after the document changed, a right click still '
      'offers a comment after the paragraph (the view knows its blocks)', (
    tester,
  ) async {
    final (c, store) = await _pump(tester);
    // An edit elsewhere: the view builds the document again.
    c.setText('${store.files[_path]!}\nA new last paragraph.\n');
    await tester.pumpAndSettle();
    await _menu(tester, 'applies', 'Comment after this paragraph');
    expect(find.byKey(const ValueKey('md-inline-editor-text')), findsOneWidget);
  }, variant: mac);

  const goldenText =
      '# Margin\n\nThe limit {== applies per customer ==}{>> Per customer or '
      'per account? <<}{@alice $_clock}{>> Per account. <<}{@bob $_clock} and '
      'is checked nightly.\n\nSettled since passage{>> [== passage ==| '
      'resolved] Typo? <<}{@bob $_clock}{>> Fixed. <<}{@alice $_clock} here.\n';

  for (final (width, name) in [(1100.0, 'wide'), (500.0, 'narrow')]) {
    testWidgets('INL-G: the margin of inline comments, open with an answer '
        'and resolved ($name)', (tester) async {
      await _pump(tester, text: goldenText, width: width);
      await expectLater(
        find.byType(MdBrowserView),
        matchesGoldenFile('../../goldens/inline_comments_$name.png'),
      );
    }, variant: mac);
  }
}
