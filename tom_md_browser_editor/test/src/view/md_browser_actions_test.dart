// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The edits through the view, as a reader makes them: the answer field and
/// its options, the proposed answer's buttons, comments added (a block's
/// button or a long press), edited and removed, a mark's menu, a member's
/// chip, Accept all; a refused edit shows why and the file as it is; a
/// read-only document still decides marks; a grade hides an action.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _path = '/docs/review_edits.md';
const _clock = '2026-11-20T09:30+01:00';

class _Grades implements TomAuthorizationAdapter {
  _Grades(this.grades);
  final Map<String, TomAuthState> grades;
  @override
  TomAuthState resolveAuth(String path) => grades[path] ?? TomAuthState.full;
}

String _fixture() =>
    File('test/fixtures/md_browser_edits/review_edits.md').readAsStringSync();

/// The browser over the edits fixture in a memory store, in a scaffold.
Future<(MdBrowserController, MdBrowserMemoryStore)> _pump(
  WidgetTester tester, {
  bool readOnly = false,
  String? text,
  MdBrowserReviewTeam? team,
}) async {
  final store = MdBrowserMemoryStore({_path: text ?? _fixture()});
  final c = browserController(
    text: store.files[_path]!,
    path: _path,
    store: store,
    author: 'alice',
    clock: () => _clock,
    readOnly: readOnly,
    team: team,
  );
  addTearDown(c.dispose);
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(actions: [MdBrowserToolbar(controller: c)]),
        body: MdBrowserView(controller: c),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (c, store);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(
    find.byKey(const ValueKey('md-inline-editor-text')),
    text,
  );
  await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ACT-1: the answer field opens with the recommended option and '
      'writes the answer with its change time; an option answers at once', (
    tester,
  ) async {
    final (c, store) = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('md-answer-Q-1')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('md-inline-editor-text')),
    );
    expect(field.controller!.text, '(a)', reason: 'the recommended option');
    await _type(tester, '(b) also CHF');
    expect(
      store.files[_path],
      contains('> **Answer ($_clock):** (b) also CHF'),
    );
    expect(find.byKey(const ValueKey('md-inline-editor')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('md-option-Q-1-a')));
    await tester.pumpAndSettle();
    expect(store.files[_path], contains('> **Answer ($_clock):** (a)\n'));
    expect(c.text, store.files[_path]);
  });

  testWidgets('ACT-2: a proposed answer is accepted, edited or discarded '
      'with its buttons', (tester) async {
    final (_, store) = await _pump(tester);
    Future<void> tapIn(String question, String button) async {
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('md-proposal-$question')),
          matching: find.byKey(
            ValueKey('md-action-review.${button}ProposalIconButton'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await tapIn('Q-2', 'accept');
    expect(
      store.files[_path],
      contains('**Answer ($_clock):** (b) half even, as the ledger does'),
    );
    await tapIn('Q-3', 'discard');
    expect(store.files[_path], isNot(contains('the account manager')));
    await tapIn('Q-4', 'edit');
    await _type(tester, 'two weeks, in writing');
    expect(
      store.files[_path],
      contains('**Answer ($_clock):** two weeks, in writing'),
    );
    expect(store.files[_path], isNot(contains('Proposed answer')));
  });

  testWidgets(
    'ACT-3: comments are added after a block (its button, the selection\'s '
    'menu), edited, and removed — an emptied one after a second Save',
    (tester) async {
      final (c, store) = await _pump(tester);
      // A long press selects a word and opens the selection's menu.
      await tester.longPress(
        find.textContaining('Limits apply per order', findRichText: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comment after this paragraph'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('md-inline-editor-text')),
      );
      expect(field.controller!.text, '⬆️ **C-3** (alice): ');
      await _type(tester, '${field.controller!.text}Per order or per day?');
      expect(
        store.files[_path],
        contains(
          '- Credit notes do not count.\n\n> ⬆️ **C-3** (alice, $_clock): Per order or per day?\n\n',
        ),
      );
      // Edit C-1 with its button.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('md-comment-C-1')),
          matching: find.byKey(
            const ValueKey('md-action-review.editCommentIconButton'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _type(
        tester,
        c
            .commentText(_comment(c, 'C-1'))!
            .replaceFirst('still right?', 'right for 2027?'),
      );
      expect(
        store.files[_path],
        contains('> ⬆️ **C-1** (alice, $_clock): Is 100 EUR right for 2027?'),
      );
      // Emptied: the first Save asks, the second removes.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('md-comment-C-3')),
          matching: find.byKey(
            const ValueKey('md-action-review.editCommentIconButton'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _type(tester, '');
      expect(
        find.byKey(const ValueKey('md-inline-editor-status')),
        findsOneWidget,
      );
      expect(store.files[_path], contains('C-3'));
      await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
      await tester.pumpAndSettle();
      expect(store.files[_path], isNot(contains('C-3')));
      // Removed with its button.
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('md-comment-C-2')),
          matching: find.byKey(
            const ValueKey('md-action-review.removeCommentIconButton'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.files[_path], isNot(contains('C-2')));
    },
  );

  testWidgets('ACT-4: a mark\'s menu accepts, rejects, removes and comments; '
      'a member\'s chip and Accept all decide that member\'s or every change', (
    tester,
  ) async {
    final (c, store) = await _pump(tester);
    Future<void> menu(String text, String item) async {
      await tester.tapOnText(find.textRange.ofSubstring(text).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('md-mark-menu-$item')));
      await tester.pumpAndSettle();
    }

    await menu('by the old rule', 'reject');
    // Rejecting a deletion keeps the text.
    expect(
      store.files[_path],
      contains('checked {++ also on weekends ++}, by the old rule with a'),
    );
    await menu('also on weekends', 'comment');
    await _type(tester, 'weekends too');
    expect(
      store.files[_path],
      contains(
        '{++ also on weekends ++}{>> [++ also on weekends ++] weekends too <<}{@$_clock}',
      ),
    );
    await menu('flagged passage', 'remove');
    expect(store.files[_path], contains('a flagged passage here.'));
    // An attributed mark (the VS Code host refuses these: vscode_extension
    // todo filed) is decided by the runtime.
    await menu('checked daily', 'accept');
    expect(store.files[_path], contains('100 EUR, checked daily and'));
    // Bob's changes, from his chip.
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('md-chip-bob')).first),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('md-chip-menu-accept')));
    await tester.pumpAndSettle();
    // His deletion and substitution are taken; his highlight is no change.
    expect(store.files[_path], isNot(contains('reviewed by hand')));
    expect(store.files[_path], contains('A monthly{>>'));
    expect(
      store.files[_path],
      contains('{== highlighted passage ==}{>> source? <<}{@bob}'),
    );
    expect(c.changeCount(author: 'bob'), 0);
    // Every change left: Accept all.
    expect(c.changeCount(), greaterThan(0));
    await tester.tap(find.byTooltip('Accept all changes'));
    await tester.pumpAndSettle();
    expect(c.changeCount(), 0);
    expect(find.byTooltip('Accept all changes'), findsNothing);
  });

  testWidgets('ACT-5: an edit of a file changed elsewhere is refused, says '
      'why, and the file is shown as it is', (tester) async {
    final (c, store) = await _pump(tester);
    store.files[_path] = store.files[_path]!.replaceFirst(
      '> **Answer:**',
      '> **Answer:** (b) from elsewhere',
    );
    await tester.tap(find.byKey(const ValueKey('md-answer-Q-1')));
    await tester.pumpAndSettle();
    await _type(tester, '(a)');
    expect(
      find.textContaining('The file changed since it was shown here'),
      findsOneWidget,
    );
    expect(store.files[_path], contains('(b) from elsewhere'));
    expect(c.text, store.files[_path]);
    expect(c.answerOf(_question(c, 'Q-1').line), '(b) from elsewhere');
  });

  testWidgets('ACT-6: a read-only document takes no typed edit, still '
      'decides marks', (tester) async {
    final (_, store) = await _pump(tester, readOnly: true);
    final before = store.files[_path];
    await tester.tap(find.byKey(const ValueKey('md-answer-Q-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('md-inline-editor')), findsNothing);
    final add = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const ValueKey('md-comment-C-1')),
        matching: find.byKey(
          const ValueKey('md-action-review.editCommentIconButton'),
        ),
      ),
    );
    expect(add.onPressed, isNull);
    expect(store.files[_path], before);
    await tester.tapOnText(find.textRange.ofSubstring('by the old rule'));
    await tester.pumpAndSettle();
    final comment = tester.widget<PopupMenuItem<String>>(
      find.byKey(const ValueKey('md-mark-menu-comment')),
    );
    expect(comment.enabled, isFalse);
    await tester.tap(find.byKey(const ValueKey('md-mark-menu-accept')));
    await tester.pumpAndSettle();
    expect(store.files[_path], isNot(contains('{-- by the old rule --}')));
  });

  testWidgets('ACT-7: an action graded none is not offered, disabled is '
      'shown inactive', (tester) async {
    addTearDown(() => TomAuthorization.adapter = null);
    TomAuthorization.adapter = _Grades({
      'tom_md_browser_editor.review.removeCommentIconButton': TomAuthState.none,
      'tom_md_browser_editor.review.acceptProposalIconButton':
          TomAuthState.disabled,
      'tom_md_browser_editor.marks.acceptMenuItem': TomAuthState.none,
    });
    await _pump(tester);
    expect(
      find.byKey(const ValueKey('md-action-review.removeCommentIconButton')),
      findsNothing,
    );
    final accept = tester.widget<IconButton>(
      find
          .byKey(const ValueKey('md-action-review.acceptProposalIconButton'))
          .first,
    );
    expect(accept.onPressed, isNull);
    await tester.tapOnText(find.textRange.ofSubstring('by the old rule'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('md-mark-menu-accept')), findsNothing);
    expect(find.byKey(const ValueKey('md-mark-menu-reject')), findsOneWidget);
  });

  testWidgets('ACT-8: a browser without a store offers no action', (
    tester,
  ) async {
    final c = browserController(text: _fixture());
    addTearDown(c.dispose);
    await pumpBrowser(tester, c, size: const Size(1000, 4000));
    expect(
      find.byKey(const ValueKey('md-action-review.editCommentIconButton')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('md-answer-Q-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('md-inline-editor')), findsNothing);
  });
}

MdBrowserTarget _question(MdBrowserController c, String id) => MdBrowserTarget(
  MdBrowserItemKind.question,
  c.document.annotations
      .firstWhere((a) => a.id == id && a.kind.name == 'question')
      .line,
);

MdBrowserTarget _comment(MdBrowserController c, String id) => MdBrowserTarget(
  MdBrowserItemKind.comment,
  c.document.annotations
      .firstWhere((a) => a.id == id && a.kind.name == 'comment')
      .line,
);
