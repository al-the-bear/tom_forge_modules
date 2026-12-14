// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Inline comments as written (D39 §2.4, decisions IC-1 (a), IC-2 (a)): the
/// steps of test/fixtures/md_inline_comments/steps.json — comments added,
/// answered, resolved, opened again and removed, and the refusals (code, a
/// mark, a blank line, a delimiter) — leave `expected.md` byte for byte; an
/// added comment is what the VS Code extension's MD Browser page writes for
/// the same passage (`page.json`: its `mdbSelectionMark` and
/// `mdbOwnToken`); and the TypeScript runtime reads `expected.md` as the
/// Dart runtime does (`expected.ts.json`). The two JSON files are written by
/// tool/md_inline_comments_readback.cjs; `expected.md` and `trace.json`
/// (what the page is asked) are written by this test with
/// MDB_WRITE_FIXTURES=1, then checked by hand and committed.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/md_inline_comments';
const _path = '/doc.md';

Map<String, dynamic> _json(String name) =>
    jsonDecode(File('$_dir/$name').readAsStringSync()) as Map<String, dynamic>;

/// The marks as both runtimes list them.
List<List<Object?>> _marks(String text) => [
  for (final m in SpecReviewAnnotations(
    SpecDocument()..setContent('t', text),
  ).listMarks())
    [m.markKind.name, m.comment, m.authors, m.changedAt],
];

void main() {
  final scenario = _json('steps.json');
  final clock = scenario['clock'] as String;

  Future<String> replay({
    void Function(int, Map<String, dynamic>, MdEditOutcome, String)? each,
  }) async {
    final store = MdBrowserMemoryStore({
      _path: File('$_dir/${scenario['document']}').readAsStringSync(),
    });
    var i = 0;
    for (final step
        in (scenario['steps'] as List).cast<Map<String, dynamic>>()) {
      final c = MdBrowserController(
        text: store.files[_path]!,
        path: _path,
        store: store,
        author: step['author'] as String?,
        clock: () => clock,
      );
      MdBrowserTarget thread(int n) {
        final all = [
          for (var b = 0; b < c.document.blocks.length; b++)
            for (final t in c.inlineThreadsOf(b)) c.threadTarget(b, t)!,
        ];
        return all[n - 1];
      }

      final MdEditOutcome o;
      if (step['add'] != null) {
        final passage = step['add'] as String;
        final block = c.document.blocks.firstWhere(
          (b) => b.text.contains(passage),
        );
        o = await c.addInlineComment(
          block.startLine,
          passage,
          step['comment'] as String,
        );
      } else if (step['answer'] != null) {
        o = await c.answerInlineComment(
          thread(step['answer'] as int),
          step['text'] as String,
        );
      } else if (step['resolve'] != null) {
        o = await c.resolveInlineComment(thread(step['resolve'] as int));
      } else if (step['reopen'] != null) {
        o = await c.reopenInlineComment(thread(step['reopen'] as int));
      } else {
        o = await c.removeInlineComment(thread(step['remove'] as int));
      }
      each?.call(i++, step, o, store.files[_path]!);
      c.dispose();
    }
    return store.files[_path]!;
  }

  test('MDB-IC-1: the steps write expected.md, each with its outcome', () async {
    final write = Platform.environment['MDB_WRITE_FIXTURES'] == '1';
    final trace = <Map<String, Object?>>[];
    var before = File('$_dir/${scenario['document']}').readAsStringSync();
    final text = await replay(
      each: (i, step, o, after) {
        // What the page is asked for the same passage (tool/md_inline_comments_readback.cjs).
        if (step['add'] != null && o.ok && step['author'] != null) {
          trace.add({
            'step': i + 1,
            'before': before,
            'passage': step['add'],
            'comment': step['comment'],
            'author': step['author'],
            'time': clock,
          });
        }
        before = after;
        expect(
          o.ok ? 'written' : o.detail ?? o.problem!.name,
          step['outcome'],
          reason: 'step ${i + 1} ${jsonEncode(step)}',
        );
      },
    );
    final file = File('$_dir/expected.md');
    if (write) {
      file.writeAsStringSync(text);
      File('$_dir/trace.json').writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(trace)}\n',
      );
    }
    expect(text, file.readAsStringSync());
  });

  test('MDB-IC-2: an added comment is what the MD Browser page writes for '
      'the same passage', () async {
    final page = _json('page.json');
    final adds = (page['adds'] as List).cast<Map<String, dynamic>>();
    expect(adds, isNotEmpty);
    await replay(
      each: (i, step, o, text) {
        final want = adds.where((a) => a['step'] == i + 1).firstOrNull;
        if (want == null) return;
        expect(text, want['text'], reason: 'step ${i + 1}');
      },
    );
  });

  test('MDB-IC-3: the TypeScript runtime reads expected.md as the Dart '
      'runtime does: each comment, answer and resolved comment with its '
      'authors and time', () {
    final text = File('$_dir/expected.md').readAsStringSync();
    final ts = _json('expected.ts.json');
    expect(_marks(text), ts['marks']);
    final threads = [
      for (final b in MdBrowserDocument.parse(text).blocks)
        ...mdInlineThreads(b.text),
    ];
    expect(
      [
        for (final t in threads)
          [t.passage, t.comment, t.authors, t.resolved, t.replies.length],
      ],
      [
        [
          'applies per customer',
          'Per customer or per account?',
          ['alice'],
          true,
          2,
        ],
        ['Credit notes', 'Which notes?', <String>[], false, 0],
      ],
    );
  });
}
