// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// What an item the navigation API reveals is.
enum MdBrowserItemKind {
  /// A heading.
  heading,

  /// A question (of a question block).
  question,

  /// A comment paragraph.
  comment,

  /// An inline mark (insertion, deletion, substitution, highlight, comment).
  mark,

  /// A conflict block.
  conflict;

  /// Whether an annotation of [kind] is an item of this kind.
  bool matches(SpecReviewAnnotationKind kind) => switch (this) {
    question => kind == SpecReviewAnnotationKind.question,
    comment => kind == SpecReviewAnnotationKind.comment,
    mark => kind == SpecReviewAnnotationKind.mark,
    conflict => kind == SpecReviewAnnotationKind.conflict,
    heading => false,
  };
}

/// An item of the document, addressed by the runtime's position of it: its
/// 0-based [line] in the text (a question's header line, a comment's and a
/// conflict's first line, a heading's line), and for a mark its [index]
/// among the marks that start on that line.
@immutable
class MdBrowserTarget {
  /// An item of [kind] at [line] (a mark: the [index]-th starting there).
  const MdBrowserTarget(this.kind, this.line, [this.index = 0]);

  /// The heading on [line].
  const MdBrowserTarget.heading(this.line)
    : kind = MdBrowserItemKind.heading,
      index = 0;

  /// What it is.
  final MdBrowserItemKind kind;

  /// Its line (0-based).
  final int line;

  /// A mark's index among the marks starting on [line]; 0 otherwise.
  final int index;

  /// The targets of [annotations] (as `SpecReviewAnnotations.list` answers
  /// them, in document order), one per annotation in the same order.
  static List<MdBrowserTarget> forAnnotations(
    Iterable<SpecReviewAnnotation> annotations,
  ) {
    final marksOnLine = <int, int>{};
    return [
      for (final a in annotations)
        switch (a.kind) {
          SpecReviewAnnotationKind.mark => MdBrowserTarget(
            MdBrowserItemKind.mark,
            a.line,
            marksOnLine.update(a.line, (n) => n + 1, ifAbsent: () => 0),
          ),
          SpecReviewAnnotationKind.question => MdBrowserTarget(
            MdBrowserItemKind.question,
            a.line,
          ),
          SpecReviewAnnotationKind.comment => MdBrowserTarget(
            MdBrowserItemKind.comment,
            a.line,
          ),
          SpecReviewAnnotationKind.conflict => MdBrowserTarget(
            MdBrowserItemKind.conflict,
            a.line,
          ),
        },
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is MdBrowserTarget &&
      other.kind == kind &&
      other.line == line &&
      other.index == index;

  @override
  int get hashCode => Object.hash(kind, line, index);

  @override
  String toString() =>
      'MdBrowserTarget(${kind.name}, line $line'
      '${kind == MdBrowserItemKind.mark ? ', #$index' : ''})';
}
