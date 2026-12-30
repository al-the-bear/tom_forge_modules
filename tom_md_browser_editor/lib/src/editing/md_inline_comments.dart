// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Inline comments: a comment on a passage, written as a commented highlight
/// with its attribution token (SOM §11.9.3, §11.9.8, §11.9.10),
/// `{== passage ==}{>> comment <<}{@alice 2026-11-20T09:30+01:00}`, read as a
/// thread with its answers and resolved in place:
///
/// - **an answer** is a comment mark right after the thread, with its own
///   token: `…{@alice …}{>> because <<}{@bob …}`;
/// - **resolved**, the highlight goes and the comment stays quoting its
///   passage with `| resolved` (as a change comment records `| accepted`):
///   `passage{>> [== passage ==| resolved] comment <<}{@alice …}`, its
///   answers after it — until the round's marks are cleared.
///
/// The text functions follow the VS Code extension's MD Browser page where it
/// has them (`mdbOwnToken`, `mdbLocateSelection`, `mdbSelectionMark` in
/// `media/markdownBrowser/blocks.js`).
library;

/// The text a mark may not hold: a mark delimiter.
final mdbMarkDelimiter = RegExp(
  r'\{>>|<<\}|\{==|==\}|\{\+\+|\+\+\}|\{--|--\}|\{~~|~~\}|~>|\{@',
);

final _markScan = RegExp(
  r'\{\+\+[\s\S]*?\+\+\}|\{--[\s\S]*?--\}|\{~~[\s\S]*?~~\}|\{==[\s\S]*?==\}'
  r'|\{>>[\s\S]*?<<\}|\{@[^{}\n]*\}',
);

/// The attribution token of a mark the user makes: `{@alice <time>}`, or
/// `{@<time>}` without a member id (the time is always recorded, SOM §11.9.10).
String mdInlineToken(String? memberId, String time) =>
    memberId != null && memberId.isNotEmpty ? '{@$memberId $time}' : '{@$time}';

/// Where [selected] (the text selected in the rendered block) is in the
/// block's [source]: runs of white space match any white space; it must be
/// there once, or as often as in the rendered text ([renderedCount]), the
/// [occurrence]-th then being it. The page's `mdbLocateSelection` without
/// the context around the selection.
({int start, int end})? mdLocateSelection(
  String source,
  String selected, {
  int occurrence = 0,
  int renderedCount = 1,
}) {
  final text = selected.trim();
  if (text.isEmpty) return null;
  final pattern = RegExp(
    RegExp.escape(text).replaceAll(RegExp(r'(\\s|\s)+'), r'\s+'),
  );
  final found = pattern.allMatches(source).toList();
  if (found.length == 1) {
    return (start: found.first.start, end: found.first.end);
  }
  if (found.length > 1 &&
      found.length == renderedCount &&
      occurrence >= 0 &&
      occurrence < found.length) {
    return (start: found[occurrence].start, end: found[occurrence].end);
  }
  return null;
}

/// Why a passage cannot be commented.
enum MdInlineRefusal {
  /// Nothing is selected.
  emptySelection,

  /// The comment is empty.
  emptyComment,

  /// A mark delimiter in the passage or the comment.
  delimiter,

  /// The passage or the comment spans a blank line.
  blankLine,

  /// The passage lies in or across another mark: marks do not nest.
  insideMark,

  /// The passage is code: marks are not read there.
  inCode,

  /// The passage is not found in the block's text (it crosses formatting),
  /// or more than once.
  notFound,
}

/// The block's [source] with [comment] on the passage at [start]..[end],
/// signed by [token]: the page's `mdbSelectionMark` for a comment. White
/// space at the passage's edges stays outside the mark.
({String? text, MdInlineRefusal? refusal}) mdCommentPassage(
  String source,
  int start,
  int end,
  String comment,
  String token,
) {
  var s = start, e = end;
  while (s < e && RegExp(r'\s').hasMatch(source[s])) {
    s++;
  }
  while (e > s && RegExp(r'\s').hasMatch(source[e - 1])) {
    e--;
  }
  final selected = source.substring(s, e);
  final note = comment.trim();
  MdInlineRefusal? refuse;
  if (selected.isEmpty) {
    refuse = MdInlineRefusal.emptySelection;
  } else if (RegExp(r'\n[ \t]*\n').hasMatch(selected)) {
    refuse = MdInlineRefusal.blankLine;
  } else if (mdbMarkDelimiter.hasMatch(selected)) {
    refuse = MdInlineRefusal.insideMark;
  } else if (_markScan
      .allMatches(source)
      .any((m) => s < m.end && e > m.start)) {
    refuse = MdInlineRefusal.insideMark;
  } else if (note.isEmpty) {
    refuse = MdInlineRefusal.emptyComment;
  } else if (mdbMarkDelimiter.hasMatch(note)) {
    refuse = MdInlineRefusal.delimiter;
  } else if (RegExp(r'\n[ \t]*\n').hasMatch(note)) {
    refuse = MdInlineRefusal.blankLine;
  }
  if (refuse != null) return (text: null, refusal: refuse);
  return (
    text:
        '${source.substring(0, s)}{== $selected ==}{>> $note <<}$token'
        '${source.substring(e)}',
    refusal: null,
  );
}

/// A comment on a passage of a block: its comment, its answers, whether
/// resolved, and where it is in the block's text.
class MdInlineThread {
  /// A thread.
  const MdInlineThread({
    required this.start,
    required this.end,
    required this.passage,
    required this.comment,
    required this.authors,
    required this.changedAt,
    required this.resolved,
    required this.replies,
    required this.markIndex,
    required this.markup,
  });

  /// Where it starts in the block's text (the highlight, or the resolved
  /// comment).
  final int start;

  /// Where it ends, after its last answer.
  final int end;

  /// The passage commented on.
  final String passage;

  /// The comment.
  final String comment;

  /// Its token's members.
  final List<String> authors;

  /// Its token's change time, or null.
  final String? changedAt;

  /// Whether it is resolved.
  final bool resolved;

  /// Its answers, in order.
  final List<MdInlineReply> replies;

  /// The index of its first mark among the block's marks (the runtime's
  /// count: a commented highlight is one mark, each answer one).
  final int markIndex;

  /// The thread's first mark as written (the highlight with its comment and
  /// token, or the resolved comment with its token).
  final String markup;
}

/// An answer to an inline comment.
class MdInlineReply {
  /// An answer.
  const MdInlineReply(this.comment, this.authors, this.changedAt);

  /// Its text.
  final String comment;

  /// Its token's members.
  final List<String> authors;

  /// Its token's change time, or null.
  final String? changedAt;
}

final _mark = RegExp(
  r'(?:\{\+\+[\s\S]*?\+\+\}|\{--[\s\S]*?--\}|\{~~[\s\S]*?~~\}'
  r'|\{==([\s\S]*?)==\}(?:\{>>([\s\S]*?)<<\})?|\{>>([\s\S]*?)<<\})'
  r'(?:\{@([^}\n]*)\})?(?:\{#[^}\n]*\})?',
);

/// A resolved comment's quote: `[== passage ==| resolved]`.
final mdResolvedQuote = RegExp(r'^\s*\[==\s?([\s\S]*?)\s?==\|\s*resolved\]\s*');

final _time = RegExp(r'^\d{4}-\d{2}-\d{2}T');

(List<String>, String?) _token(String? inside) {
  if (inside == null) return (const [], null);
  final authors = <String>[];
  String? time;
  for (final w in inside.trim().split(RegExp(r'\s+'))) {
    if (w.isEmpty || w.startsWith('+') || w.startsWith('-')) continue;
    if (_time.hasMatch(w)) {
      time = w;
    } else {
      authors.addAll(w.split(',').where((a) => a.isNotEmpty));
    }
  }
  return (authors, time);
}

/// [text] with code (fenced blocks, code spans) blanked out, offsets kept:
/// marks are not read there.
String _withoutCode(String text) {
  final out = StringBuffer();
  var fence = false;
  for (final line in text.split('\n')) {
    if (RegExp(r'^\s{0,3}(`{3,}|~{3,})').hasMatch(line)) {
      fence = !fence;
      out.write(' ' * line.length);
    } else if (fence) {
      out.write(' ' * line.length);
    } else {
      out.write(
        line.replaceAllMapped(
          RegExp(r'(`+)[\s\S]*?\1'),
          (m) => ' ' * m.group(0)!.length,
        ),
      );
    }
    out.write('\n');
  }
  return out.toString().substring(0, text.length);
}

/// The inline comments of a block's [text], in order.
List<MdInlineThread> mdInlineThreads(String text) {
  final scan = _withoutCode(text);
  final marks = _mark.allMatches(scan).toList();
  final threads = <MdInlineThread>[];
  var k = 0;
  while (k < marks.length) {
    final m = marks[k];
    final raw = text.substring(m.start, m.end);
    final highlight = m.group(1);
    final highlightComment = m.group(2);
    final comment = m.group(3);
    final resolved = comment == null
        ? null
        : mdResolvedQuote.firstMatch(comment);
    if ((highlight == null || highlightComment == null) && resolved == null) {
      k++;
      continue;
    }
    final (authors, time) = _token(m.group(4));
    final replies = <MdInlineReply>[];
    var end = m.end;
    var j = k + 1;
    while (j < marks.length &&
        marks[j].start == end &&
        marks[j].group(3) != null &&
        !RegExp(r'^\s*\[').hasMatch(marks[j].group(3)!)) {
      final r = marks[j];
      final (ra, rt) = _token(r.group(4));
      replies.add(MdInlineReply(r.group(3)!.trim(), ra, rt));
      end = r.end;
      j++;
    }
    threads.add(
      MdInlineThread(
        start: m.start,
        end: end,
        passage: resolved != null
            ? resolved.group(1)!.trim()
            : highlight!.trim(),
        comment: resolved != null
            ? comment!.substring(resolved.end).trim()
            : highlightComment!.trim(),
        authors: authors,
        changedAt: time,
        resolved: resolved != null,
        replies: replies,
        markIndex: k,
        markup: raw,
      ),
    );
    k = j;
  }
  return threads;
}

/// [text] with the thread [t]'s first mark written resolved: the highlight
/// removed, the comment quoting its passage with `| resolved`, the token and
/// the answers kept.
String mdResolveThread(String text, MdInlineThread t) {
  final m = _mark.matchAsPrefix(text, t.start)!;
  // `{==` passage `==}{>>` comment `<<}`, then the token.
  final token = text.substring(
    m.start + 3 + m.group(1)!.length + 6 + m.group(2)!.length + 3,
    m.end,
  );
  return '${text.substring(0, t.start)}${t.passage}'
      '{>> [== ${t.passage} ==| resolved] ${t.comment} <<}$token'
      '${text.substring(m.end)}';
}

/// [text] with the resolved thread [t] open again: its passage highlighted,
/// the comment on it.
String mdReopenThread(String text, MdInlineThread t) {
  final m = _mark.matchAsPrefix(text, t.start)!;
  // `{>>` comment `<<}`, then the token.
  final token = text.substring(m.start + 3 + m.group(3)!.length + 3, m.end);
  final before = text.substring(0, t.start);
  final at = before.lastIndexOf(t.passage);
  if (at < 0 || at + t.passage.length != t.start) {
    // The passage is no longer right before it: the comment goes back on
    // its own passage text.
    return '$before{== ${t.passage} ==}{>> ${t.comment} <<}$token'
        '${text.substring(m.end)}';
  }
  return '${before.substring(0, at)}{== ${t.passage} ==}{>> ${t.comment} <<}'
      '$token${text.substring(m.end)}';
}

/// [text] with [reply] written as the thread [t]'s last answer, signed by
/// [token].
String mdAnswerThread(
  String text,
  MdInlineThread t,
  String reply,
  String token,
) =>
    '${text.substring(0, t.end)}{>> ${reply.trim()} <<}$token'
    '${text.substring(t.end)}';
