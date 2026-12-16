// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The component edits as the VS Code extension's MD Browser does (D39
/// §2.3): every review round of test/fixtures/md_browser_edits/ — answers,
/// options, proposed answers, comment paragraphs, inline marks one by one,
/// by author and all, a file changed elsewhere, a merged team round
/// consolidated (its conflicts decided — an alternative, the base, a
/// rewrite, kept open —, a team answer as prefilled, a question kept
/// open), a document of a release in work (accepted proposals and text
/// edits as release change marks, a mixed edit refused) — replayed through
/// the
/// component writes the same bytes, step by step, as the page and its host
/// wrote (`<name>.replay.json`, written by tool/md_browser_edit_replay.cjs
/// from the page's own scripts and the host's own functions), and reads the
/// same review team from the round's `round.yaml`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/md_browser_edits';

/// The question [id]'s target.
MdBrowserTarget _question(MdBrowserController c, String id) {
  final a = c.document.annotations.firstWhere(
    (a) => a.kind == SpecReviewAnnotationKind.question && a.id == id,
  );
  return MdBrowserTarget(MdBrowserItemKind.question, a.line);
}

/// The comment [id]'s target.
MdBrowserTarget _comment(MdBrowserController c, String id) {
  final a = c.document.annotations.firstWhere(
    (a) => a.kind == SpecReviewAnnotationKind.comment && a.id == id,
  );
  return MdBrowserTarget(MdBrowserItemKind.comment, a.line);
}

/// The first mark whose markup holds [snippet], as the page finds it.
MdBrowserTarget _mark(MdBrowserController c, String snippet) {
  final entries = SpecReviewAnnotations(
    SpecDocument()..setContent(kMdBrowserValuePath, c.text),
  ).listMarks();
  final k = entries.indexWhere((m) => m.markup.contains(snippet));
  return MdBrowserTarget.forAnnotations(
    c.document.annotations,
  ).where((t) => t.kind == MdBrowserItemKind.mark).toList()[k];
}

Future<MdEditOutcome> _act(
  MdBrowserController c,
  Map<String, dynamic> step,
) async {
  if (step['answer'] != null) {
    return c.answer(
      _question(c, step['answer'] as String),
      step['text'] as String,
    );
  }
  if (step['option'] != null) {
    return c.pickOption(
      _question(c, step['option'] as String),
      step['letter'] as String,
    );
  }
  if (step['proposal'] != null) {
    final action = step['action'] as String;
    return c.settleProposal(
      _question(c, step['proposal'] as String),
      accept: action != 'discard',
      edited: action == 'edit' ? step['text'] as String : null,
    );
  }
  if (step['addComment'] != null) {
    final block = c.document.blocks.firstWhere(
      (b) => b.text.contains(step['addComment'] as String),
    );
    return c.addComment(
      block.startLine,
      c.commentHead() + (step['text'] as String),
    );
  }
  if (step['editComment'] != null) {
    final target = _comment(c, step['editComment'] as String);
    final replace = (step['replace'] as List).cast<String>();
    return c.editComment(
      target,
      c.commentText(target)!.replaceFirst(replace[0], replace[1]),
    );
  }
  if (step['removeComment'] != null) {
    return c.removeComment(_comment(c, step['removeComment'] as String));
  }
  if (step['mark'] != null) {
    final target = _mark(c, step['mark'] as String);
    return switch (step['do'] as String) {
      'accept' => c.decideMark(target, MdMarkAction.accept),
      'reject' => c.decideMark(target, MdMarkAction.reject),
      'remove' => c.decideMark(target, MdMarkAction.remove),
      'comment' => c.commentOnMark(target, step['text'] as String),
      _ => c.editMarkComment(target, step['text'] as String),
    };
  }
  if (step['conflict'] != null) {
    final a = c.document.annotations.firstWhere(
      (a) =>
          a.kind == SpecReviewAnnotationKind.conflict &&
          a.id == step['conflict'],
    );
    final target = MdBrowserTarget(MdBrowserItemKind.conflict, a.line);
    if (step['rewrite'] != null) {
      return c.decideConflict(
        target,
        MdConflictChoice.rewrite(step['rewrite'] as String),
      );
    }
    if (step['keepOpen'] == true) {
      return c.decideConflict(
        target,
        MdConflictChoice.open(c.conflictOpenSummary(target)),
      );
    }
    return c.decideConflict(
      target,
      MdConflictChoice.letter(step['choose'] as String),
    );
  }
  if (step['teamAnswer'] != null) {
    final q = _question(c, step['teamAnswer'] as String);
    return c.answer(q, c.teamAnswerInitial(q.line));
  }
  if (step['keepOpen'] != null) {
    final q = _question(c, step['keepOpen'] as String);
    return c.keepQuestionOpen(q, c.questionOpenSummary(q.line));
  }
  if (step['editBlock'] != null) {
    // A paragraph edited in place (track changes off).
    final b = c.document.blocks.indexWhere(
      (b) => b.text.contains(step['editBlock'] as String),
    );
    final source = c.document.blocks[b].text;
    final replace = (step['replace'] as List).cast<String>();
    return c.editBlock(b, source, source.replaceFirst(replace[0], replace[1]));
  }
  if (step['author'] != null) {
    return c.decideAllChanges(
      accept: step['do'] == 'accept',
      author: step['author'] as String,
    );
  }
  return c.decideAllChanges(accept: step['all'] == 'accept');
}

void main() {
  final scenarios =
      Directory(_dir)
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.endsWith('.steps.json'))
          .map((n) => n.substring(0, n.length - '.steps.json'.length))
          .toList()
        ..sort();

  test('MDB-ED-0: every scenario has its replay', () {
    expect(scenarios, hasLength(8));
    for (final name in scenarios) {
      expect(
        File('$_dir/$name.replay.json').existsSync(),
        isTrue,
        reason: name,
      );
    }
  });

  for (final name in scenarios) {
    test('MDB-ED: $name writes what the MD Browser page writes', () async {
      final scenario =
          jsonDecode(File('$_dir/$name.steps.json').readAsStringSync())
              as Map<String, dynamic>;
      final replay =
          jsonDecode(File('$_dir/$name.replay.json').readAsStringSync())
              as Map<String, dynamic>;
      final document = scenario['document'] as String;
      final path = '$_dir/$document';
      final store = MdBrowserMemoryStore({path: File(path).readAsStringSync()});
      // The team, read from the round file as the host reads it.
      MdBrowserReviewTeam? team;
      for (final f in MdBrowserReviewTeam.teamFiles(path)) {
        if (File(f).existsSync()) {
          team = MdBrowserReviewTeam.fromReview(File(f).readAsStringSync());
          break;
        }
      }
      expect(
        [
          for (final m in team?.members ?? const <MdBrowserMember>[])
            [m.id, m.displayName, m.role, m.guest],
        ],
        [
          for (final m in replay['team'] as List)
            [m['memberId'], m['displayName'], m['role'], m['guest'] == true],
        ],
        reason: 'the review team',
      );
      final c = MdBrowserController(
        text: store.files[path]!,
        path: path,
        store: store,
        author: scenario['author'] as String?,
        clock: () => replay['clock'] as String,
        team: team,
        // A document of a release in work: the host's release, its change
        // items (the writer the extension's host makes for them).
        release: scenario['release'] == null
            ? null
            : MdBrowserRelease(
                changeItems:
                    ((scenario['release'] as Map)['changeItems'] as List)
                        .cast<String>(),
              ),
      );
      addTearDown(c.dispose);
      final steps = (scenario['steps'] as List).cast<Map<String, dynamic>>();
      final expected = (replay['steps'] as List).cast<Map<String, dynamic>>();
      for (var i = 0; i < steps.length; i++) {
        final step = steps[i];
        final want = expected[i];
        final at = '$name step ${i + 1} ${jsonEncode(step)}';
        if (step['external'] != null) {
          final change = (step['external'] as List).cast<String>();
          store.files[path] = store.files[path]!.replaceFirst(
            change[0],
            change[1],
          );
        } else {
          final outcome = await _act(c, step);
          expect(
            switch (outcome.problem) {
              null => 'written',
              MdEditProblem.unchanged => 'unchanged',
              MdEditProblem.fileChanged || MdEditProblem.mixedEdit => 'refused',
              final p => p.name,
            },
            want['outcome'],
            reason: at,
          );
        }
        expect(store.files[path], want['text'], reason: at);
        // Written or refused, the browser shows the file as it is now.
        if (step['external'] == null) {
          expect(c.text, store.files[path], reason: at);
        }
      }
    });
  }
}
