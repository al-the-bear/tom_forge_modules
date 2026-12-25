// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Track changes in the view: edit mode and the track changes switch in the
/// toolbar (on by default when reviewing, remembered per document by the
/// host); a block edited in place shows its changes as typed — added text
/// underlined, removed text struck through, in the author's review colour —
/// and is written with its changes marked; the changes are accepted or
/// rejected singly, by author or all.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _path = '/docs/track.md';
const _clock = '2026-12-14T16:00+01:00';
const _plain =
    '# Limits\n\nThe order limit applies per customer.\n\n'
    '```text\nlimit = 100\n```\n';

final _team = MdBrowserReviewTeam.fromReview(
  'members:\n  - {id: alice, name: Alice}\n  - {id: bob, name: Bob}\n',
);

Future<(MdBrowserController, MdBrowserMemoryStore)> _pump(
  WidgetTester tester, {
  String text = _plain,
  String author = 'bob',
  bool reviewing = false,
  MdBrowserTrackingMemory? memory,
}) async {
  final store = MdBrowserMemoryStore({_path: text});
  final c = browserController(
    text: text,
    path: _path,
    store: store,
    author: author,
    clock: () => _clock,
    team: _team,
    reviewing: reviewing,
    trackingMemory: memory,
  );
  addTearDown(c.dispose);
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            MdBrowserToolbar(controller: c),
            Expanded(child: MdBrowserView(controller: c)),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (c, store);
}

Finder get _editMode =>
    find.byKey(const ValueKey('md-browser-editing.editModeIconButton'));
Finder get _trackSwitch =>
    find.byKey(const ValueKey('md-browser-editing.trackChangesIconButton'));
Finder get _editButtons =>
    find.byKey(const ValueKey('md-action-editing.editBlockIconButton'));
Finder get _field => find.byKey(const ValueKey('md-inline-editor-text'));

TextEditingController _controller(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!;

/// Opens the editor of the block whose text holds [text].
Future<void> _edit(WidgetTester tester, String text) async {
  if (_editButtons.evaluate().isEmpty) {
    await tester.tap(_editMode);
    await tester.pumpAndSettle();
  }
  final buttons = _editButtons.evaluate().toList();
  for (var i = 0; i < buttons.length; i++) {
    final block = find.ancestor(
      of: _editButtons.at(i),
      matching: find.byType(Stack),
    );
    final holds = find.descendant(
      of: block.first,
      matching: find.textContaining(text, findRichText: true),
    );
    if (holds.evaluate().isNotEmpty) {
      await tester.tap(_editButtons.at(i));
      await tester.pumpAndSettle();
      return;
    }
  }
  fail('no editable block holds "$text"');
}

/// Types [text] key by key at the caret [at] of the field.
Future<void> _type(WidgetTester tester, int at, String text) async {
  await tester.showKeyboard(_field);
  var caret = at;
  for (final ch in text.split('')) {
    final now = _controller(tester).text;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: now.substring(0, caret) + ch + now.substring(caret),
        selection: TextSelection.collapsed(offset: caret + 1),
      ),
    );
    await tester.pump();
    caret = _controller(tester).selection.baseOffset;
  }
}

/// Presses backspace [n] times at the caret [at].
Future<void> _backspace(WidgetTester tester, int at, int n) async {
  await tester.showKeyboard(_field);
  var caret = at;
  for (var k = 0; k < n; k++) {
    final now = _controller(tester).text;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: now.substring(0, caret - 1) + now.substring(caret),
        selection: TextSelection.collapsed(offset: caret - 1),
      ),
    );
    await tester.pump();
    caret = _controller(tester).selection.baseOffset;
  }
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('md-inline-editor-save')));
  await tester.pumpAndSettle();
}

/// The style the field shows [text] with.
TextStyle? _styleOf(WidgetTester tester, String text) {
  final span = _controller(
    tester,
  ).buildTextSpan(context: tester.element(_field), withComposing: false);
  TextStyle? found;
  span.visitChildren((s) {
    if (s is TextSpan && s.text == text) found = s.style;
    return found == null;
  });
  return found;
}

void main() {
  group('track changes: the switch', () {
    testWidgets('TRC-1: off for ordinary text, on when reviewing or when the '
        'document holds review marks; the host remembers the switch per '
        'document', (tester) async {
      final memory = MdBrowserTrackingMap();
      var (c, _) = await _pump(tester, memory: memory);
      expect(c.tracking, isFalse);
      expect(tester.widget<IconButton>(_trackSwitch).isSelected, isFalse);
      (c, _) = await _pump(tester, reviewing: true, memory: memory);
      expect(c.tracking, isTrue);
      (c, _) = await _pump(
        tester,
        text: 'A {++ new ++}{@alice} word.\n',
        memory: memory,
      );
      expect(c.tracking, isTrue);
      // Switched off for the document: remembered by the host.
      await tester.tap(_trackSwitch);
      await tester.pumpAndSettle();
      expect(c.tracking, isFalse);
      expect(memory.trackingOf(_path), isFalse);
      (c, _) = await _pump(tester, reviewing: true, memory: memory);
      expect(c.tracking, isFalse);
    });
  });

  group('track changes: typing', () {
    testWidgets('TRC-2: typed changes are shown as typed and written as marks '
        'signed by the author', (tester) async {
      final (c, store) = await _pump(tester, reviewing: true);
      await _edit(tester, 'order limit');
      expect(find.text('Text — your changes are tracked'), findsOneWidget);
      // "order" removed, "daily" added.
      await _backspace(tester, 'The order'.length, 'order '.length);
      await _type(
        tester,
        'The order limit applies per customer'.length,
        ' daily',
      );
      expect(
        _controller(tester).text,
        'The order limit applies per customer daily.',
      );
      final bob = MdBrowserStyle.of(
        Theme.of(tester.element(_field)).colorScheme,
      ).memberColor('bob', _team);
      final removed = _styleOf(tester, ' order');
      expect(removed?.decoration, TextDecoration.lineThrough);
      expect(removed?.color, bob);
      final added = _styleOf(tester, ' daily');
      expect(added?.decoration, TextDecoration.underline);
      expect(added?.color, bob);
      await _save(tester);
      expect(
        store.files[_path],
        contains(
          'The {-- order --}{@bob $_clock}limit applies per '
          '{~~ customer. ~> customer daily. ~~}{@bob $_clock}',
        ),
      );
      expect(c.text, store.files[_path]);
      expect(_field, findsNothing);
    });

    testWidgets('TRC-3: typing on in one\'s own change updates its mark; a '
        'change inside another author\'s mark stands beside it', (
      tester,
    ) async {
      const text =
          '# T\n\nThe limit {++ applies per customer ++}{@alice $_clock} '
          'daily.\n';
      final (_, store) = await _pump(tester, text: text);
      await _edit(tester, 'daily');
      await _type(tester, 'The limit applies per'.length, ' each');
      await _save(tester);
      expect(
        store.files[_path],
        contains(
          'The limit {++ applies per ++}{@alice $_clock} {++ each ++}'
          '{@bob $_clock} {++ customer ++}{@alice $_clock} daily.',
        ),
      );
      await _edit(tester, 'daily');
      await _type(tester, 'The limit applies per each'.length, 'one');
      await _save(tester);
      expect(store.files[_path], contains('{++ eachone ++}{@bob $_clock}'));
    });

    testWidgets('TRC-4: code is never marked; with track changes off the '
        'change is made', (tester) async {
      final (c, store) = await _pump(tester, reviewing: true);
      await _edit(tester, 'limit = 100');
      await _type(tester, '```text\nlimit = 1'.length, '5');
      await _save(tester);
      expect(store.files[_path], contains('```text\nlimit = 1500\n```'));
      c.tracking = false;
      await tester.pumpAndSettle();
      await _edit(tester, 'order limit');
      expect(find.text('Text — your changes are tracked'), findsNothing);
      await _type(tester, 'The'.length, ' new');
      await _save(tester);
      expect(store.files[_path], contains('The new order limit'));
    });

    testWidgets('TRC-5: only text is edited in place; the edit buttons go '
        'with edit mode', (tester) async {
      await _pump(
        tester,
        text: '# T\n\nText.\n\n> ⬆️ **C-1** (alice, $_clock): a comment\n',
      );
      expect(_editButtons, findsNothing);
      await tester.tap(_editMode);
      await tester.pumpAndSettle();
      expect(_editButtons, findsNWidgets(2)); // the heading and the text
      await tester.tap(_editMode);
      await tester.pumpAndSettle();
      expect(_editButtons, findsNothing);
    });
  });

  group('track changes: deciding', () {
    testWidgets('TRC-6: the changes are accepted or rejected singly, by '
        'author or all', (tester) async {
      const text =
          '# T\n\nA {++ new ++}{@alice $_clock} rule for the members of the '
          'club and an {-- old --}{@bob $_clock} limit.\n';
      final (c, store) = await _pump(tester, text: text);
      await _edit(tester, 'rule');
      await _type(tester, 'A new rule'.length, ' here');
      await _save(tester);
      final edited = store.files[_path]!;
      expect(edited, contains('rule {++ here ++}{@bob $_clock}'));
      expect(c.changeCount(), 3);
      expect(c.changeCount(author: 'bob'), 2);
      // Singly: Alice's insertion accepted.
      final first = c.document.blocks.expand((b) => b.marks).first;
      expect((await c.decideMark(first, MdMarkAction.accept)).ok, isTrue);
      expect(store.files[_path], contains('A new rule'));
      // By author: Bob's rejected.
      expect(
        (await c.decideAllChanges(accept: false, author: 'bob')).ok,
        isTrue,
      );
      expect(
        store.files[_path],
        contains('A new rule for the members of the club and an old limit.'),
      );
      expect(c.changeCount(), 0);
      // All, from the toolbar.
      c.setText(edited);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('md-browser-review.rejectAllIconButton')),
      );
      await tester.pumpAndSettle();
      expect(c.changeCount(), 0);
    });
  });

  testWidgets('TRC-G: the changes as typed', (tester) async {
    await _pump(tester, reviewing: true);
    await _edit(tester, 'order limit');
    await _backspace(tester, 'The order'.length, 'order '.length);
    await _type(
      tester,
      'The order limit applies per customer'.length,
      ' daily',
    );
    await expectLater(
      find.byKey(const ValueKey('md-inline-editor')),
      matchesGoldenFile('../../goldens/track_changes_typed.png'),
    );
  });
}
