// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A team review round as the reviews folder records it (webwork D39
/// §11.2): the review's `review.yaml` (its documents, members, coordinator
/// and rounds with their *sent* records) and the round's
/// `round-<n>/consolidated/merge-report.json`; the earlier round folder
/// (`round.yaml`, `merged/merge-report.json`) is read too.
library;

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../view/md_browser_style.dart';

/// What a merge did (`merge-report.json`, the runtime's
/// `SpecReviewMergeReport`): who reviewed, and how many of each outcome.
class MdMergeReport {
  const MdMergeReport._({
    required this.reviewers,
    required this.conflicts,
    required this.votes,
    required this.unanimous,
    required this.answers,
    required this.comments,
    required this.additions,
    required this.guestQuestions,
  });

  /// Reads a `merge-report.json`. Throws a [FormatException] when it is not
  /// one.
  factory MdMergeReport.parse(String json) {
    final raw = jsonDecode(json);
    if (raw is! Map<String, dynamic> || raw['reviewers'] is! List) {
      throw const FormatException('merge-report.json: no reviewers');
    }
    int count(String key) => (raw[key] as List?)?.length ?? 0;
    return MdMergeReport._(
      reviewers: [
        for (final r in raw['reviewers'] as List)
          MdBrowserMember(
            '${(r as Map)['memberId']}',
            displayName: r['displayName'] == null
                ? null
                : '${r['displayName']}',
            role: r['role'] == null ? null : '${r['role']}',
            guest: r['guest'] == true,
          ),
      ],
      conflicts: [
        for (final c in (raw['conflicts'] as List? ?? const []))
          '${(c as Map)['id']}',
      ],
      votes: count('votes'),
      unanimous: count('unanimous'),
      answers: count('answers'),
      comments: count('comments'),
      additions: count('additions'),
      guestQuestions: count('guestQuestions'),
    );
  }

  /// Every returned copy's reviewer, in round order.
  final List<MdBrowserMember> reviewers;

  /// The conflict blocks the merge wrote (their ids).
  final List<String> conflicts;

  /// Base marks left with votes.
  final int votes;

  /// Base marks every copy decided alike.
  final int unanimous;

  /// Base questions the copies answered.
  final int answers;

  /// New comments.
  final int comments;

  /// Items the copies added.
  final int additions;

  /// Questions proposing a guest for the team.
  final int guestQuestions;
}

/// Where a review round stands.
enum MdRoundState {
  /// Copies were sent; none merged yet.
  sent,

  /// The returned copies are merged; conflicts are still to be decided.
  consolidating,

  /// Merged, and every conflict of the document decided.
  consolidated,
}

/// A review round of a document.
class MdReviewRound {
  /// A round.
  const MdReviewRound({
    required this.team,
    this.reviewName,
    this.round,
    this.coordinator,
    this.sent = const {},
    this.report,
    this.earlierLayout = false,
  });

  /// The review's name (its folder), or null for an earlier round folder.
  final String? reviewName;

  /// The round's number, or null for an earlier round folder.
  final int? round;

  /// The members, guests marked.
  final MdBrowserReviewTeam team;

  /// The coordinator's member id, or null.
  final String? coordinator;

  /// Member id → when the copy was sent, as `review.yaml` records it.
  final Map<String, String> sent;

  /// The merge report, or null before the merge.
  final MdMergeReport? report;

  /// Whether read from an earlier round folder (`round.yaml`, `merged/`).
  final bool earlierLayout;

  /// The members whose copy came back (the merge report's reviewers).
  List<String> get returned => [
    for (final r in report?.reviewers ?? const <MdBrowserMember>[]) r.id,
  ];

  /// Where the round stands, given the conflicts still to be decided in
  /// the merged document.
  MdRoundState state({required int openConflicts}) => report == null
      ? MdRoundState.sent
      : openConflicts > 0
      ? MdRoundState.consolidating
      : MdRoundState.consolidated;

  /// The files a document of a review round is described by, nearest
  /// layout first: `(review file, merge report)` — the review's
  /// `review.yaml` and the round's `consolidated/merge-report.json` for a
  /// document in a round folder `round-<n>/` (D39 §11.2), then the earlier
  /// round folder's `round.yaml` and `merged/merge-report.json` (the
  /// document in `merged/`, or in the round folder itself).
  static List<(String, String)> filesFor(
    String documentPath, {
    p.Context? path,
  }) {
    final ctx = path ?? p.posix;
    final dir = ctx.dirname(documentPath);
    final out = <(String, String)>[];
    for (var d = dir; ctx.dirname(d) != d; d = ctx.dirname(d)) {
      if (RegExp(r'^round-\d+$').hasMatch(ctx.basename(d))) {
        out.add((
          ctx.join(ctx.dirname(d), 'review.yaml'),
          ctx.join(d, 'consolidated', 'merge-report.json'),
        ));
        break;
      }
    }
    final round = ctx.basename(dir) == 'merged' ? ctx.dirname(dir) : dir;
    out.add((
      ctx.join(round, 'round.yaml'),
      ctx.join(round, 'merged', 'merge-report.json'),
    ));
    return out;
  }

  /// The round of the document at [documentPath], read with [read] (null
  /// or a throw: no such file); null when no review file is found.
  static Future<MdReviewRound?> read(
    String documentPath,
    Future<String?> Function(String path) read, {
    p.Context? path,
  }) async {
    Future<String?> tryRead(String file) async {
      try {
        return await read(file);
      } on Object {
        return null;
      }
    }

    final ctx = path ?? p.posix;
    for (final (reviewFile, reportFile) in filesFor(documentPath, path: ctx)) {
      final review = await tryRead(reviewFile);
      if (review == null) continue;
      final reportText = await tryRead(reportFile);
      final report = reportText == null
          ? null
          : MdMergeReport.parse(reportText);
      if (ctx.basename(reviewFile) == 'round.yaml') {
        return MdReviewRound(
          team: MdBrowserReviewTeam.fromReview(review),
          report: report,
          earlierLayout: true,
        );
      }
      final roundDir = ctx.dirname(ctx.dirname(reportFile));
      final number = int.parse(ctx.basename(roundDir).substring(6));
      return parseReview(
        review,
        round: number,
        reviewName: ctx.basename(ctx.dirname(reviewFile)),
        report: report,
      );
    }
    return null;
  }

  /// A round of the review [yamlText] (`review.yaml`): its team, its
  /// coordinator and round [round]'s *sent* records.
  static MdReviewRound parseReview(
    String yamlText, {
    required int round,
    String? reviewName,
    MdMergeReport? report,
  }) {
    final raw = loadYaml(yamlText);
    final sent = <String, String>{};
    final rounds = raw is YamlMap ? raw['rounds'] : null;
    if (rounds is YamlList) {
      for (final r in rounds) {
        if (r is YamlMap && r['round'] == round && r['sent'] is YamlMap) {
          (r['sent'] as YamlMap).forEach((k, v) => sent['$k'] = '$v');
        }
      }
    }
    return MdReviewRound(
      team: MdBrowserReviewTeam.fromReview(yamlText),
      reviewName:
          (raw is YamlMap ? raw['name'] : null)?.toString() ?? reviewName,
      round: round,
      coordinator: (raw is YamlMap ? raw['coordinator'] : null)?.toString(),
      sent: sent,
      report: report,
    );
  }
}
