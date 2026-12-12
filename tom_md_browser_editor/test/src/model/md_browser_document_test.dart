// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

void main() {
  group('MdBrowserDocument blocks', () {
    test(
      'DOC-1: blocks are the runtime\'s paragraphs; a fence, a heading and '
      'display math are blocks of their own; a loose list stays one block',
      () {
        const text =
            '# H\nPara one\nstill one\n\n```dart\ncode\n\nmore\n```\n\n'
            r'$$'
            '\nx^2\n'
            r'$$'
            '\n\n- a\n\n- b\n  continued\n\n## Next';
        final d = MdBrowserDocument.parse(text);
        expect(
          [for (final b in d.blocks) (b.startLine, b.endLine, b.kind)],
          [
            (0, 0, MdBlockKind.markdown),
            (1, 2, MdBlockKind.markdown),
            (4, 8, MdBlockKind.markdown),
            (10, 12, MdBlockKind.math),
            (14, 17, MdBlockKind.markdown),
            (19, 19, MdBlockKind.markdown),
          ],
        );
        expect(d.blockAt(6), 2);
        expect(d.blockAt(13), -1);
      },
    );

    test('DOC-2: question, comment and conflict blocks carry the runtime\'s '
        'annotations; marks are targets of their block', () {
      final d = MdBrowserDocument.parse(fixtureText('team_round_merged'));
      final kinds = {for (final b in d.blocks) b.startLine: b.kind};
      expect(
        kinds.values,
        containsAll([
          MdBlockKind.question,
          MdBlockKind.comment,
          MdBlockKind.conflict,
        ]),
      );
      final conflict = d.blocks.firstWhere(
        (b) => b.kind == MdBlockKind.conflict,
      );
      expect(conflict.annotations.single.id, 'X-1');
      final marks = d.blocks.expand((b) => b.marks).toList();
      expect(marks, [
        const MdBrowserTarget(MdBrowserItemKind.mark, 2),
        const MdBrowserTarget(MdBrowserItemKind.mark, 13),
      ]);
    });
  });

  group('MdBrowserDocument headings', () {
    test('DOC-3: SOM headings carry their id and dotted full id; levels past six '
        'and heading divs are headings; anchors are unique', () {
      const text =
          '# <!--[SBP]--> Blueprint\n\n## <!--[STKG]--> Stake\n\n'
          '####### <!--[DEEP]--> Deep one\n\n<div class="heading8"><!--[DEEPER]--> Deeper</div>\n\n'
          '## <!--[TOENV]--> Env\n\n## Stake\n\nSetext\n===';
      final d = MdBrowserDocument.parse(text);
      expect(
        [
          for (final h in d.headings)
            (h.level, h.id, h.fullId, h.text, h.anchor),
        ],
        [
          (1, 'SBP', 'SBP', 'Blueprint', 'blueprint'),
          (2, 'STKG', 'SBP.STKG', 'Stake', 'stake'),
          (7, 'DEEP', 'SBP.STKG.DEEP', 'Deep one', 'deep-one'),
          (8, 'DEEPER', 'SBP.STKG.DEEP.DEEPER', 'Deeper', 'deeper'),
          (2, 'TOENV', 'SBP.TOENV', 'Env', 'env'),
          (2, null, '', 'Stake', 'stake-1'),
          (1, null, '', 'Setext', 'setext'),
        ],
      );
      expect(d.headings.first.label, 'SBP Blueprint');
      expect(d.anchorLine('stake-1'), 10);
      expect(d.anchorLine('SBP.STKG'), 2);
      expect(d.anchorLine('toenv'), 8);
      expect(d.blocks[2].markdown, '###### Deep one');
    });

    test('DOC-4: explicit ids and record rows are anchors; section references '
        'resolve to headings before rows, a row\'s own id included', () {
      final d = MdBrowserDocument.parse(fixtureText('large_som_document'));
      expect(d.headingWithAnchor('SBP')?.id, 'SBP');
      final row = d.anchorLine('DCLSE-ITEM-1');
      expect(row, isNotNull);
      expect(d.lines[row!], contains('DCLSE-ITEM-1'));
      final refs = d.sectionRefs(
        'See TERQ-REQU-CONFIRM-LATENCY and SBP > STKG, not FR-02.',
      );
      expect(refs.map((r) => r.ids), [
        ['TERQ-REQU-CONFIRM-LATENCY'],
        ['SBP', 'STKG'],
      ]);
      expect(
        refs.first.line,
        d.headings.firstWhere((h) => h.id == 'TERQ-REQU-CONFIRM-LATENCY').line,
      );
      // KEATT-KEYA-1 is a heading and a row id: the heading wins.
      final heading = d.headings.firstWhere((h) => h.id == 'KEATT-KEYA-1');
      expect(d.sectionRefs('KEATT-KEYA-1').single.line, heading.line);
    });
  });

  group('MdBrowserDocument items', () {
    test(
      'DOC-5: every annotation the runtime lists is located by its target',
      () {
        for (final name in ['review_notation', 'team_round_merged']) {
          final d = MdBrowserDocument.parse(fixtureText(name));
          final targets = MdBrowserTarget.forAnnotations(d.annotations);
          expect(targets, hasLength(d.annotations.length));
          for (final t in targets) {
            expect(d.locate(t), isNotNull, reason: '$name $t');
          }
        }
      },
    );

    test('DOC-6: marks on one line are told apart by their index', () {
      final d = MdBrowserDocument.parse(fixtureText('review_notation'));
      final marks = MdBrowserTarget.forAnnotations(
        d.annotations,
      ).where((t) => t.kind == MdBrowserItemKind.mark).toList();
      expect(marks.map((m) => (m.line, m.index)), [
        (4, 0),
        (4, 1),
        (5, 0),
        (5, 1),
        (7, 0),
      ]);
      expect(d.locate(marks[3]), (d.blockAt(5), 3));
      expect(
        d.locate(const MdBrowserTarget(MdBrowserItemKind.mark, 5, 7)),
        isNull,
      );
    });

    test('DOC-7: mdAnchorId writes GitHub anchors', () {
      expect(mdAnchorId('Hello World!'), 'hello-world');
      expect(mdAnchorId(' Grüße — und mehr '), 'grüße-und-mehr');
    });
  });
}
