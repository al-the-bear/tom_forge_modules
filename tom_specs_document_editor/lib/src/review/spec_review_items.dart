// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// How many open review items stand under a section: the review-state badge
/// beside its headline (`tom_specs_editor_specification.md` §23.2, D5).
@immutable
class SpecReviewTally {
  /// The counts.
  const SpecReviewTally({
    this.questions = 0,
    this.comments = 0,
    this.marks = 0,
    this.conflicts = 0,
  });

  /// Questions without an answer.
  final int questions;

  /// Comment paragraphs.
  final int comments;

  /// Inline marks (release change marks not counted: they are not decided
  /// here).
  final int marks;

  /// Conflicts without a decision.
  final int conflicts;

  /// Everything open.
  int get total => questions + comments + marks + conflicts;

  SpecReviewTally _plus(SpecReviewAnnotation a) => SpecReviewTally(
    questions:
        questions + (a.kind == SpecReviewAnnotationKind.question ? 1 : 0),
    comments: comments + (a.kind == SpecReviewAnnotationKind.comment ? 1 : 0),
    marks: marks + (a.kind == SpecReviewAnnotationKind.mark ? 1 : 0),
    conflicts:
        conflicts + (a.kind == SpecReviewAnnotationKind.conflict ? 1 : 0),
  );
}

/// The open review items of a document, read through the runtime, in
/// document order: what the badges count and *next* / *previous* step
/// through (`tom_specs_editor_specification.md` §23.2).
class SpecReviewItems {
  SpecReviewItems._(this.items) {
    for (final a in items) {
      final segs = a.path.split('/');
      for (var n = 1; n <= segs.length; n++) {
        final at = segs.take(n).join('/');
        _tally[at] = (_tally[at] ?? const SpecReviewTally())._plus(a);
      }
    }
  }

  /// The open items of [document]: unanswered questions, comments, marks
  /// that are no release change marks, undecided conflicts.
  factory SpecReviewItems.of(SpecDocument document) => SpecReviewItems._([
    for (final a in SpecReviewAnnotations(document).list())
      if (_open(a)) a,
  ]);

  static bool _open(SpecReviewAnnotation a) => switch (a.kind) {
    SpecReviewAnnotationKind.question => a.open,
    SpecReviewAnnotationKind.comment => true,
    SpecReviewAnnotationKind.mark => !a.releaseChange,
    SpecReviewAnnotationKind.conflict => a.open || a.unresolved,
  };

  /// The items, in document order.
  final List<SpecReviewAnnotation> items;

  final _tally = <String, SpecReviewTally>{};

  /// The items under [path] (the section and everything below it).
  SpecReviewTally tallyUnder(String path) =>
      _tally[path] ?? const SpecReviewTally();

  /// The item after [current] (the first when null or the last).
  SpecReviewAnnotation? next(SpecReviewAnnotation? current) {
    if (items.isEmpty) return null;
    final at = current == null ? -1 : _indexOf(current);
    return items[(at + 1) % items.length];
  }

  /// The item before [current] (the last when null or the first).
  SpecReviewAnnotation? previous(SpecReviewAnnotation? current) {
    if (items.isEmpty) return null;
    final at = current == null ? 0 : _indexOf(current);
    return items[(at - 1 + items.length) % items.length];
  }

  int _indexOf(SpecReviewAnnotation a) => items.indexWhere(
    (x) =>
        x.path == a.path &&
        x.field == a.field &&
        x.line == a.line &&
        x.kind == a.kind,
  );
}
