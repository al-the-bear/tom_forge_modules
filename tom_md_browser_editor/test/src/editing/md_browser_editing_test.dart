// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The edit layer apart from the replay: what is refused and why, the store's
/// guard (a CRLF file keeps its endings), and the review team of a SOM
/// document and of a round file.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _doc =
    '# T\n\nA {++ new ++} and {++ shipped ++}{#CHI-ITEM-1} text.\n\n'
    '> **❓ Q-1 — X:** y?\n>\n> **Answer:**\n';

MdBrowserController _controller({
  MdBrowserStore? store,
  bool readOnly = false,
}) => MdBrowserController(
  text: _doc,
  path: store == null ? null : '/d.md',
  store: store,
  readOnly: readOnly,
  clock: () => '2026-11-20T09:30+01:00',
);

MdBrowserTarget _q(MdBrowserController c) => MdBrowserTarget(
  MdBrowserItemKind.question,
  c.document.annotations
      .firstWhere((a) => a.kind == SpecReviewAnnotationKind.question)
      .line,
);

void main() {
  group('MdBrowserEditing refusals', () {
    test('EDT-1: without a store nothing is written', () async {
      final c = _controller();
      addTearDown(c.dispose);
      expect(c.canEdit, isFalse);
      expect((await c.answer(_q(c), 'x')).problem, MdEditProblem.notEditable);
      expect(
        (await c.decideAllChanges(accept: true)).problem,
        MdEditProblem.notEditable,
      );
    });

    test(
      'EDT-2: a read-only document takes no typed edit; marks are decided',
      () async {
        final store = MdBrowserMemoryStore({'/d.md': _doc});
        final c = _controller(store: store, readOnly: true);
        addTearDown(c.dispose);
        expect((await c.answer(_q(c), 'x')).problem, MdEditProblem.readOnly);
        expect(
          (await c.addComment(0, '${c.commentHead()}x')).problem,
          MdEditProblem.readOnly,
        );
        final marks = MdBrowserTarget.forAnnotations(
          c.document.annotations,
        ).where((t) => t.kind == MdBrowserItemKind.mark).toList();
        expect(
          (await c.commentOnMark(marks.first, 'why')).problem,
          MdEditProblem.readOnly,
        );
        expect(
          (await c.decideMark(marks.first, MdMarkAction.accept)).ok,
          isTrue,
        );
        expect(store.files['/d.md'], contains('A new and'));
      },
    );

    test('EDT-3: a release change mark is never decided; an item not in the '
        'document is not found; Accept all leaves release marks', () async {
      final store = MdBrowserMemoryStore({'/d.md': _doc});
      final c = _controller(store: store);
      addTearDown(c.dispose);
      final marks = MdBrowserTarget.forAnnotations(
        c.document.annotations,
      ).where((t) => t.kind == MdBrowserItemKind.mark).toList();
      expect(
        (await c.decideMark(marks[1], MdMarkAction.accept)).problem,
        MdEditProblem.releaseChange,
      );
      expect(
        (await c.decideMark(
          const MdBrowserTarget(MdBrowserItemKind.mark, 0, 3),
          MdMarkAction.accept,
        )).problem,
        MdEditProblem.notFound,
      );
      expect((await c.decideAllChanges(accept: true)).ok, isTrue);
      expect(
        store.files['/d.md'],
        contains('A new and {++ shipped ++}{#CHI-ITEM-1}'),
      );
      expect(
        (await c.decideAllChanges(accept: true)).problem,
        MdEditProblem.unchanged,
      );
    });

    test('EDT-4: the runtime\'s refusal is passed on', () async {
      final store = MdBrowserMemoryStore({'/d.md': _doc});
      final c = _controller(store: store);
      addTearDown(c.dispose);
      final mark = MdBrowserTarget.forAnnotations(c.document.annotations).first;
      final o = await c.commentOnMark(mark, 'a {++ nested ++} mark');
      expect(o.problem, MdEditProblem.refusedByRuntime);
      expect(o.detail, isNotEmpty);
      expect(store.files['/d.md'], _doc);
    });
  });

  group('MdBrowserTextStore', () {
    test('EDT-5: the guard refuses changed lines and keeps CRLF', () async {
      final store = MdBrowserMemoryStore({'/c.md': 'a\r\nb\r\nc'});
      final ok = await store.applyLineEdit(
        '/c.md',
        const MdLineEdit(
          startLine: 1,
          endLine: 2,
          expected: 'b',
          replacement: 'B\nB2',
        ),
      );
      expect(ok.text, 'a\r\nB\r\nB2\r\nc');
      final stale = await store.applyLineEdit(
        '/c.md',
        const MdLineEdit(
          startLine: 1,
          endLine: 2,
          expected: 'b',
          replacement: 'x',
        ),
      );
      expect(stale.refusal, MdEditRefusal.changed);
      final gone = await store.applyLineEdit(
        '/c.md',
        const MdLineEdit(
          startLine: 7,
          endLine: 9,
          expected: '',
          replacement: 'x',
        ),
      );
      expect(gone.refusal, MdEditRefusal.outOfRange);
    });
  });

  group('MdBrowserReviewTeam', () {
    test('EDT-6: a SOM document\'s review team: ids, names, roles, guests', () {
      final doc = SpecDocument();
      const list = 'SBP/reviewTeam/RVMEM-MEMB-LST';
      for (final (id, name, role, guest) in [
        ('alice', 'Alice Owner', 'Product owner', ''),
        ('bob', '', '', 'yes'),
        ('', 'Nobody', '', ''),
      ]) {
        final item = doc.addListItem(list);
        doc.setFormField('$item/content', 'memberId', id);
        doc.setFormField('$item/content', 'displayName', name);
        doc.setFormField('$item/content', 'role', role);
        doc.setFormField('$item/content', 'guest', guest);
      }
      final team = MdBrowserReviewTeam.fromDocument(doc, 'SBP');
      expect(
        [for (final m in team.members) (m.id, m.displayName, m.role, m.guest)],
        [
          ('alice', 'Alice Owner', 'Product owner', false),
          ('bob', 'bob', 'reviewer', true),
        ],
      );
      expect(
        MdBrowserReviewTeam.fromDocument(SpecDocument(), 'SBP').members,
        isEmpty,
      );
    });

    test('EDT-8: a review\'s review.yaml (D39 §11.2): its members by id and '
        'name; found from any folder of a round', () {
      final team = MdBrowserReviewTeam.fromReview(
        'documents: [limits.md]\ncoordinator: alice\nmembers:\n'
        '  - id: alice\n    name: Alice Owner\n    address: a@x\n'
        '  - id: erin\n    name: Erin Ops\n    guest: true\n',
      );
      expect(
        [for (final m in team.members) (m.id, m.displayName, m.guest)],
        [('alice', 'Alice Owner', false), ('erin', 'Erin Ops', true)],
      );
      for (final at in [
        '/s/reviews/limits/round-2/outbound/base/limits.md',
        '/s/reviews/limits/round-2/returned/bob/limits.md',
        '/s/reviews/limits/round-2/consolidated/limits.md',
      ]) {
        expect(
          MdBrowserReviewTeam.teamFiles(at).first,
          '/s/reviews/limits/review.yaml',
          reason: at,
        );
      }
    });

    test(
      'EDT-7: a round file\'s team, then its guests; where round files are',
      () {
        final team = MdBrowserReviewTeam.fromReview(
          'format: 1\nteam:\n  - memberId: a\n    displayName: A\n    role: r\n'
          'guests:\n  - memberId: g\n    displayName: G\n    role: x\n',
        );
        expect(
          [for (final m in team.members) (m.id, m.guest)],
          [('a', false), ('g', true)],
        );
        expect(
          () => MdBrowserReviewTeam.fromReview('format: 1\n'),
          throwsFormatException,
        );
        expect(MdBrowserReviewTeam.teamFiles('/r/merged/doc.md'), [
          '/r/merged/round.yaml',
          '/r/round.yaml',
        ]);
      },
    );
  });
}
