// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Writes the consolidation round fixture: a base and the returned copies of
/// two members and a guest, merged with the TomSpecs runtime's mergeReviews
/// into a document with four conflicts, members' answers (one question most
/// members answered alike, one they split on), a guest's change, a comment
/// and a guest question, and its merge report — in both layouts:
///
/// - webwork D39 §11.2: `test/fixtures/md_team_review/reviews/limits/`
///   (`review.yaml`, `round-1/outbound/base/`, `round-1/returned/<member>/`,
///   `round-1/consolidated/` with `merge-report.json`);
/// - the earlier round folder the extension reads:
///   `test/fixtures/md_browser_edits/round_consolidation/` (`round.yaml`,
///   `base.md`, one copy per member, `merged/` with `merge-report.json`).
///
/// Run it as the `regenerate:` entry of buildkit.yaml:
/// `buildkit -p MDBRWS :regenerate --only consolidation-round-fixture`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _team = [
  SpecReviewMember(
    memberId: 'alice',
    displayName: 'Alice Owner',
    role: 'Product owner',
  ),
  SpecReviewMember(memberId: 'bob', displayName: 'Bob Dev', role: 'Developer'),
];
const _guest = SpecReviewMember(
  memberId: 'erin',
  displayName: 'Erin Ops',
  role: 'Operations',
);

const _base =
    '# Limits\n\nIntro {++ fast ++} text.\n\nThe limit is 100 EUR.\n\n'
    'Orders ship within 5 days.\n\nReturns are accepted for 30 days.\n\n'
    'Payments are due in 14 days.\n\nMore text here.\n\n'
    '> **❓ Q-1 — Currency:** EUR only?\n> - **(a)** yes\n> - (b) also CHF\n'
    '>\n> **Answer:**\n\n'
    '> **❓ Q-2 — Channel:** Which channel?\n> - **(a)** email\n'
    '> - (b) portal\n>\n> **Answer:**\n';

String _answer(String text, String question, String answer) {
  final at = text.indexOf('❓ $question');
  final marker = text.indexOf('**Answer:**', at);
  return text.replaceRange(
    marker,
    marker + '**Answer:**'.length,
    '**Answer:** $answer',
  );
}

final _copies = {
  'alice': _answer(
    _answer(
      _base
          .replaceFirst('{++ fast ++}', 'fast')
          .replaceFirst('100 EUR', '200 EUR')
          .replaceFirst('5 days', '3 days')
          .replaceFirst('30 days', '60 days')
          .replaceFirst('14 days', '10 days'),
      'Q-1',
      '(b)',
    ),
    'Q-2',
    '(a)',
  ),
  'bob': _answer(
    _answer(
      _base
          .replaceFirst('100 EUR', '300 EUR')
          .replaceFirst('5 days', '7 days')
          .replaceFirst('30 days', '45 days')
          .replaceFirst('14 days', '20 days')
          .replaceFirst(
            'More text here.',
            'More text here.\n\n> ⬆️ **C-1** (bob): check the limit',
          ),
      'Q-1',
      '(b)',
    ),
    'Q-2',
    '(b) the portal is newer',
  ),
  'erin': _answer(
    _base.replaceFirst('More text', 'More, revised, text'),
    'Q-1',
    '(a) Swiss',
  ),
};

void _write(String path, String text) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
}

void main() {
  SpecReviewedCopy<String> copy(SpecReviewMember m) => SpecReviewedCopy(
    memberId: m.memberId,
    displayName: m.displayName,
    role: m.role,
    document: _copies[m.memberId]!,
  );
  final result = mergeReviews<String>(
    _base,
    [copy(_team[0]), copy(_team[1]), copy(_guest)],
    const SpecReviewMergeOptions(
      team: _team,
      date: '2026-11-05',
      author: 'Alice Owner',
    ),
  );
  final report =
      '${const JsonEncoder.withIndent('  ').convert(result.report.toJson())}\n';

  // webwork D39 §11.2.
  const review = 'test/fixtures/md_team_review/reviews/limits';
  _write(
    '$review/review.yaml',
    'name: limits\n'
        'documents:\n  - limits.md\n'
        'coordinator: alice\n'
        'members:\n'
        '  - id: alice\n    name: Alice Owner\n    role: Product owner\n'
        '    address: alice@example.com\n'
        '  - id: bob\n    name: Bob Dev\n    role: Developer\n'
        '    address: bob@example.com\n'
        'guests:\n'
        '  - id: erin\n    name: Erin Ops\n    role: Operations\n'
        'rounds:\n'
        '  - round: 1\n'
        '    sent:\n'
        '      alice: 2026-11-05\n      bob: 2026-11-05\n      erin: 2026-11-05\n',
  );
  _write('$review/round-1/outbound/base/limits.md', _base);
  for (final m in [..._team, _guest]) {
    _write(
      '$review/round-1/returned/${m.memberId}/limits.md',
      _copies[m.memberId]!,
    );
  }
  _write('$review/round-1/consolidated/limits.md', result.merged);
  _write('$review/round-1/consolidated/merge-report.json', report);

  // The earlier round folder (what the extension reads).
  const round = 'test/fixtures/md_browser_edits/round_consolidation';
  _write(
    '$round/round.yaml',
    'format: 1\ndocument: limits.md\nkind: markdown\nbase: base.md\n'
        'extension: .md\ncreated: 2026-11-05T09:00+01:00\ndate: 2026-11-05\n'
        'author: Alice Owner\nteam:\n'
        '  - memberId: alice\n    displayName: Alice Owner\n'
        '    role: Product owner\n'
        '  - memberId: bob\n    displayName: Bob Dev\n    role: Developer\n'
        'guests:\n'
        '  - memberId: erin\n    displayName: Erin Ops\n    role: Operations\n',
  );
  _write('$round/base.md', _base);
  for (final m in [..._team, _guest]) {
    _write('$round/${m.memberId}.md', _copies[m.memberId]!);
  }
  _write('$round/merged/limits.md', result.merged);
  _write('$round/merged/merge-report.json', report);
}
