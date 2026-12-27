// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Writes the merged team-review fixture (test/fixtures/md_browser/
/// team_round_merged.md and its .team.json) with the TomSpecs runtime's
/// mergeReviews, from a base and the copies of two members and a guest: a
/// base mark voted on, a conflict, members' answers, a guest's change and a
/// comment. Run it as the `regenerate:` entry of buildkit.yaml:
/// `buildkit -p MDBRWS :regenerate --only team-round-fixture`.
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
    'More text here.\n\n> **❓ Q-1 — Currency:** EUR only?\n> - **(a)** yes\n'
    '> - (b) also CHF\n>\n> **Answer:**\n';

void main() {
  SpecReviewedCopy<String> copy(SpecReviewMember m, String document) =>
      SpecReviewedCopy(
        memberId: m.memberId,
        displayName: m.displayName,
        role: m.role,
        document: document,
      );
  final merged = mergeReviews<String>(
    _base,
    [
      copy(
        _team[0],
        _base
            .replaceFirst('{++ fast ++}', 'fast')
            .replaceFirst('100', '200')
            .replaceFirst('**Answer:**', '**Answer:** (b)'),
      ),
      copy(
        _team[1],
        _base
            .replaceFirst('100', '300')
            .replaceFirst('**Answer:**', '**Answer:** (b)')
            .replaceFirst(
              'More text here.',
              'More text here.\n\n> ⬆️ **C-1** (bob): check the limit',
            ),
      ),
      copy(
        _guest,
        _base
            .replaceFirst('More text', 'More, revised, text')
            .replaceFirst('**Answer:**', '**Answer:** (a) Swiss'),
      ),
    ],
    const SpecReviewMergeOptions(
      team: _team,
      date: '2026-11-05',
      author: 'Alice Owner',
    ),
  ).merged;
  const dir = 'test/fixtures/md_browser';
  File('$dir/team_round_merged.md').writeAsStringSync(merged);
  File('$dir/team_round_merged.team.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert([
      for (final m in _team) {'memberId': m.memberId, 'displayName': m.displayName, 'role': m.role},
      {'memberId': _guest.memberId, 'displayName': _guest.displayName, 'role': _guest.role, 'guest': true},
    ])}\n',
  );
}
