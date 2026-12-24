// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show applyInlineMarksText;

const _t = '2026-12-14T16:00+01:00';
const _bob = '{@bob $_t}';

/// Types [text] at the caret [at] of the shown text, one key at a time.
int _type(MdTrackedText t, int at, String text) {
  var caret = at;
  for (final c in text.split('')) {
    caret = t.replace(caret, caret, c)!;
  }
  return caret;
}

/// Backspace [n] times at [at].
int _backspace(MdTrackedText t, int at, int n) {
  var caret = at;
  for (var k = 0; k < n; k++) {
    caret = t.replace(caret - 1, caret, '')!;
  }
  return caret;
}

/// Selects [word] in the shown text and types [text] over it.
void _over(MdTrackedText t, String word, String text) {
  final at = t.display.indexOf(word);
  t.replace(at, at + word.length, text);
}

void main() {
  group('MdTrackedText typing', () {
    test('TRK-1: typed words are an insertion signed by the author', () {
      final t = MdTrackedText.parse('The limit applies.', author: 'bob');
      _type(t, 'The limit'.length, ' still');
      expect(t.display, 'The limit still applies.');
      expect(t.marked(_bob), 'The limit {++ still ++}$_bob applies.');
    });

    test(
      'TRK-2: a removed word stays shown, struck; written as a deletion',
      () {
        final t = MdTrackedText.parse(
          'The order limit applies.',
          author: 'bob',
        );
        _backspace(t, 'The order'.length, 'order'.length + 1);
        expect(t.display, 'The order limit applies.');
        expect(t.accepted, 'The limit applies.');
        expect(
          t.marked(_bob),
          'The {-- order --}$_bob'
          'limit applies.',
        );
      },
    );

    test('TRK-3: a word typed over is a substitution', () {
      final t = MdTrackedText.parse('A limit of 100 EUR.', author: 'bob');
      _over(t, '100', '150');
      expect(t.display, 'A limit of 100150 EUR.');
      expect(t.marked(_bob), 'A limit of {~~ 100 ~> 150 ~~}$_bob EUR.');
    });

    test('TRK-4: typing inside a word changes the whole word', () {
      final t = MdTrackedText.parse('The cat sat.', author: 'bob');
      _type(t, 'The ca'.length, 'r');
      expect(t.marked(_bob), 'The {~~ cat ~> cart ~~}$_bob sat.');
      expect(
        applyInlineMarksText(t.marked(_bob), accept: true),
        'The cart sat.',
      );
      expect(
        applyInlineMarksText(t.marked(_bob), accept: false),
        'The cat sat.',
      );
    });

    test('TRK-5: typing on in the author\'s own mark updates it', () {
      const source =
          'The limit {++ still ++}{@bob 2026-12-01T10:00+01:00} applies.';
      final t = MdTrackedText.parse(source, author: 'bob');
      expect(t.display, 'The limit still applies.');
      _type(t, 'The limit still'.length, ' always');
      expect(t.marked(_bob), 'The limit {++ still always ++}$_bob applies.');
      // Removing all of it leaves no mark.
      final u = MdTrackedText.parse(source, author: 'bob');
      _backspace(u, 'The limit still'.length, 'still'.length);
      expect(u.marked(_bob), 'The limit applies.');
    });

    test('TRK-6: removing the author\'s own deletion is not possible; typing '
        'after it extends the change', () {
      const source = 'The {-- order --}{@bob 2026-12-01T10:00+01:00} limit.';
      final t = MdTrackedText.parse(source, author: 'bob');
      expect(t.display, 'The order limit.');
      // Backspace over the struck word keeps it.
      final caret = _backspace(t, 'The order'.length, 2);
      expect(t.display, 'The order limit.');
      expect(caret, 'The ord'.length);
      _type(t, 'The order'.length, ' sales');
      expect(t.marked(_bob), 'The {~~ order ~> sales ~~}$_bob limit.');
    });

    test('TRK-7: a change typed inside another author\'s mark is a mark of its '
        'own beside it', () {
      const alice = '{@alice 2026-12-01T10:00+01:00}';
      const source = 'The limit {++ applies per customer ++}$alice daily.';
      final t = MdTrackedText.parse(source, author: 'bob');
      _type(t, 'The limit applies per'.length, ' each');
      final written = t.marked(_bob);
      expect(
        written,
        'The limit {++ applies per ++}$alice {++ each ++}$_bob '
        '{++ customer ++}$alice daily.',
      );
      // Removing part of Alice's added text is Bob's deletion beside it.
      final u = MdTrackedText.parse(source, author: 'bob');
      final at = u.display.indexOf('per');
      u.replace(at, at + 'per'.length, '');
      expect(
        u.marked(_bob),
        'The limit {++ applies ++}$alice {-- per --}$_bob '
        '{++ customer ++}$alice daily.',
      );
      // Untouched, Alice's mark stays as written.
      final v = MdTrackedText.parse(source, author: 'bob');
      _type(v, 'The'.length, ' new');
      expect(
        v.marked(_bob),
        'The {++ new ++}$_bob limit {++ applies per customer ++}$alice daily.',
      );
    });

    test('TRK-8: code is never marked', () {
      final t = MdTrackedText.parse('Run `make all` now.', author: 'bob');
      _type(t, 'Run `make'.length, ' -j');
      expect(t.display, 'Run `make -j all` now.');
      expect(t.hasChanges, isFalse);
      expect(t.marked(_bob), 'Run `make -j all` now.');
      final f = MdTrackedText.parse('```\nx = 1\n```', author: 'bob');
      _type(f, '```\nx = '.length, '2');
      expect(f.marked(_bob), '```\nx = 21\n```');
    });

    test('TRK-9: a comment or highlight is not edited', () {
      const source = 'A {== flagged ==}{>> why? <<}{@alice} word.';
      final t = MdTrackedText.parse(source, author: 'bob');
      final at = t.display.indexOf('flagged');
      expect(t.replace(at, at + 2, ''), isNull);
      expect(t.replace(at + 2, at + 2, 'x'), isNull);
      _type(t, t.display.length - 1, ' here');
      expect(
        t.marked(_bob),
        'A {== flagged ==}{>> why? <<}{@alice} {~~ word. ~> word here. ~~}$_bob',
      );
    });

    test('TRK-10: without a member id the changes carry only the time', () {
      final t = MdTrackedText.parse('One two.', author: null);
      _type(t, 'One'.length, ' and');
      expect(t.marked('{@$_t}'), 'One {++ and ++}{@$_t} two.');
    });

    test('TRK-11: list items and headings keep their markers', () {
      final t = MdTrackedText.parse(
        '- first item\n- second item',
        author: 'bob',
      );
      _over(t, 'second', 'last');
      expect(
        t.marked(_bob),
        '- first item\n- {~~ second ~> last ~~}$_bob item',
      );
      final h = MdTrackedText.parse('## Order limits', author: 'bob');
      _type(h, h.display.length, ' and fees');
      expect(h.marked(_bob), '## Order limits {++ and fees ++}$_bob');
    });

    test('TRK-12: runs say what to show and whose it is', () {
      const alice = '{@alice 2026-12-01T10:00+01:00}';
      final t = MdTrackedText.parse('A {++ new ++}$alice word.', author: 'bob');
      _backspace(t, t.display.length - 1, 'word'.length);
      expect(
        [
          for (final r in t.runs)
            (t.display.substring(r.start, r.end), r.kind, r.author),
        ],
        [
          ('A ', MdTrackKind.plain, null),
          ('new', MdTrackKind.inserted, 'alice'),
          (' ', MdTrackKind.plain, null),
          ('word', MdTrackKind.deleted, 'bob'),
          ('.', MdTrackKind.plain, null),
        ],
      );
    });

    test('TRK-13: taking every change gives the text typed; undoing every '
        'change gives the text before (the runtime decides them)', () {
      String flat(String s) => s.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
      for (final (source, edit) in <(String, void Function(MdTrackedText))>[
        ('The order limit applies.', (t) => _over(t, 'order', 'sales')),
        ('One two three four five.', (t) => _backspace(t, 'One two'.length, 4)),
        ('A b c.', (t) => _type(t, 'A b'.length, ' x y')),
        ('- first\n- second', (t) => _type(t, t.display.length, ' item')),
        ('Line one.\nLine two.', (t) => _over(t, 'two', 'zwei')),
      ]) {
        final t = MdTrackedText.parse(source, author: 'bob');
        edit(t);
        final written = t.marked(_bob);
        expect(
          flat(applyInlineMarksText(written, accept: true)),
          flat(t.accepted),
          reason: written,
        );
        expect(
          flat(applyInlineMarksText(written, accept: false)),
          flat(source),
          reason: written,
        );
      }
    });
  });

  group('MdTrackedText stretch inside a line', () {
    const alice = '{@alice 2026-12-01T10:00+01:00}';

    test('TRK-STR-1: words typed after another author\'s mark, in front of '
        '…, are marked inline: no line break, accept and reject give the '
        'new and the old line', () {
      const source = 'Pay by card {++ on kiosks ++}$alice\u2026 then leave.';
      final t = MdTrackedText.parse(source, author: 'bob');
      _type(t, t.display.indexOf('\u2026'), ' only');
      final written = t.marked(_bob);
      expect(written, isNot(contains('\n')));
      // Alice's mark stays as written; Bob's change is marked inline beside
      // it (the runtime takes the … with the word).
      expect(
        written,
        'Pay by card {++ on kiosks ++}$alice'
        '{~~ \u2026 ~> only\u2026 ~~}$_bob then leave.',
      );
      expect(
        applyInlineMarksText(written, accept: true),
        'Pay by card on kiosks only\u2026 then leave.',
      );
      expect(
        applyInlineMarksText(written, accept: false),
        'Pay by card \u2026 then leave.',
      );
    });

    test('TRK-STR-2: the line context stops at the line: a change on the '
        'next line is marked as before', () {
      const source =
          'Pay by card {++ on kiosks ++}$alice\u2026\nThe limit applies.';
      final t = MdTrackedText.parse(source, author: 'bob');
      _type(t, t.display.indexOf('\u2026'), ' only');
      _type(t, t.display.indexOf('limit') + 'limit'.length, ' still');
      final written = t.marked(_bob);
      expect(written.split('\n'), hasLength(2));
      expect(written.split('\n').last, 'The limit {++ still ++}$_bob applies.');
      expect(
        applyInlineMarksText(written, accept: true),
        'Pay by card on kiosks only\u2026\nThe limit still applies.',
      );
      expect(
        applyInlineMarksText(written, accept: false),
        'Pay by card \u2026\nThe limit applies.',
      );
    });
  });
}
