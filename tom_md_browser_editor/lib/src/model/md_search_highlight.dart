// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';

/// What a search hit highlights: its [terms] (the text the search matched)
/// wherever they occur in the text of the source lines [fromLine] up to
/// [toLine] (0-based, [toLine] exclusive; null: to the end of the document).
@immutable
class MdSearchHighlight {
  /// The highlight of [terms] in lines [fromLine]..[toLine], matched ignoring
  /// case unless [caseSensitive].
  const MdSearchHighlight(
    this.terms, {
    this.caseSensitive = false,
    this.fromLine = 0,
    this.toLine,
  });

  /// The matched texts (empty ones are ignored).
  final List<String> terms;

  /// Whether a term matches only in its own case.
  final bool caseSensitive;

  /// The first line highlighted in.
  final int fromLine;

  /// The line after the last highlighted in, or null for the document's end.
  final int? toLine;

  /// Whether text on [line] is highlighted in.
  bool coversLine(int line) =>
      line >= fromLine && (toLine == null || line < toLine!);

  /// The ranges of [text] the terms cover, sorted and merged where they
  /// overlap (`(start, end)`, end exclusive).
  List<(int, int)> rangesIn(String text) {
    final found = <(int, int)>[];
    final haystack = caseSensitive ? text : text.toLowerCase();
    for (final term in terms) {
      if (term.isEmpty) continue;
      final needle = caseSensitive ? term : term.toLowerCase();
      var at = haystack.indexOf(needle);
      while (at >= 0) {
        found.add((at, at + needle.length));
        at = haystack.indexOf(needle, at + needle.length);
      }
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    final merged = <(int, int)>[];
    for (final r in found) {
      if (merged.isNotEmpty && r.$1 <= merged.last.$2) {
        final last = merged.removeLast();
        merged.add((last.$1, r.$2 > last.$2 ? r.$2 : last.$2));
      } else {
        merged.add(r);
      }
    }
    return merged;
  }

  @override
  bool operator ==(Object other) =>
      other is MdSearchHighlight &&
      listEquals(other.terms, terms) &&
      other.caseSensitive == caseSensitive &&
      other.fromLine == fromLine &&
      other.toLine == toLine;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(terms), caseSensitive, fromLine, toLine);
}
