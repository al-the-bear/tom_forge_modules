// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Edits in a release in work beside the replay
/// (test/edits_replay_equivalence_test.dart, scenario `release`): a release
/// that names no change item refuses an accepted proposal and writes
/// nothing; the host's own writer is the one used; a release change mark is
/// never decided; without a release the same accept is written plainly.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _path = 'doc.md';
const _now = '2026-12-16T10:00+01:00';
const _text =
    'Orders are kept for {~~ seven ~> ten ~~}{@bob 2026-11-12T09:00+01:00} '
    'years.\n\nSessions expire after {~~ 30 ~> 15 ~~}'
    '{@carol 2026-11-10T10:00+01:00}{#CHI-ITEM-1} minutes.\n';

(MdBrowserController, MdBrowserMemoryStore) _browser({
  MdBrowserRelease? release,
}) {
  final store = MdBrowserMemoryStore({_path: _text});
  final c = MdBrowserController(
    text: _text,
    path: _path,
    store: store,
    author: 'alice',
    clock: () => _now,
    release: release,
  );
  addTearDown(c.dispose);
  return (c, store);
}

MdBrowserTarget _mark(MdBrowserController c, String snippet) {
  final entries = SpecReviewAnnotations(
    SpecDocument()..setContent(kMdBrowserValuePath, c.text),
  ).listMarks();
  final k = entries.indexWhere((m) => m.markup.contains(snippet));
  return MdBrowserTarget.forAnnotations(
    c.document.annotations,
  ).where((t) => t.kind == MdBrowserItemKind.mark).toList()[k];
}

void main() {
  test('MDB-REL-1: without a release an accepted proposal is written '
      'plainly', () async {
    final (c, store) = _browser();
    final o = await c.decideMark(_mark(c, 'seven'), MdMarkAction.accept);
    expect(o.ok, isTrue);
    expect(store.files[_path], startsWith('Orders are kept for ten years.'));
  });

  test('MDB-REL-2: a release naming no change item refuses an accepted '
      'proposal; nothing is written', () async {
    final (c, store) = _browser(
      release: const MdBrowserRelease(changeItems: []),
    );
    final o = await c.decideMark(_mark(c, 'seven'), MdMarkAction.accept);
    expect(o.problem, MdEditProblem.refusedByRuntime);
    expect(store.files[_path], _text);
  });

  test(
    'MDB-REL-3: the host\'s own writer writes the release change mark',
    () async {
      final made = <String>[];
      final (c, store) = _browser(
        release: MdBrowserRelease(
          changeItems: const ['CHI-ITEM-9'],
          writerFor: (document, at) {
            made.add(at);
            return SpecChangeWriter(
              document,
              SpecChangeContext(const ['CHI-ITEM-7'], author: 'host', at: at),
            );
          },
        ),
      );
      final o = await c.decideMark(_mark(c, 'seven'), MdMarkAction.accept);
      expect(o.ok, isTrue);
      expect(made, [_now]);
      expect(
        store.files[_path],
        contains('{~~ seven ~> ten ~~}{@host $_now}{#CHI-ITEM-7}'),
      );
    },
  );

  test('MDB-REL-4: a release change mark is never decided, in a release or '
      'not', () async {
    final (c, store) = _browser(
      release: const MdBrowserRelease(changeItems: ['CHI-ITEM-3']),
    );
    final o = await c.decideMark(_mark(c, '30 ~> 15'), MdMarkAction.accept);
    expect(o.problem, MdEditProblem.releaseChange);
    expect(store.files[_path], _text);
  });

  test(
    'MDB-REL-5: a rejected proposal is written plainly in a release',
    () async {
      final (c, store) = _browser(
        release: const MdBrowserRelease(changeItems: ['CHI-ITEM-3']),
      );
      final o = await c.decideMark(_mark(c, 'seven'), MdMarkAction.reject);
      expect(o.ok, isTrue);
      expect(
        store.files[_path],
        startsWith('Orders are kept for seven years.'),
      );
    },
  );
}
