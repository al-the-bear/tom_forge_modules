// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The text functions of the VS Code extension's MD Browser page that
/// compute its edits (answers, proposed answers, comment blocks), in Dart and
/// to the byte: `media/shared/mdQuestions.js` and `media/markdownBrowser/
/// blocks.js`. The component's edits must write what the page writes (the
/// replay test holds them to it), so these follow the page line by line and
/// keep its names.
library;

/// A guarded edit of a document's lines: lines [startLine] to [endLine]
/// (exclusive) become [replacement] when they still hold [expected].
class MdLineEdit {
  /// The edit of lines [startLine]..[endLine] (exclusive).
  const MdLineEdit({
    required this.startLine,
    required this.endLine,
    required this.expected,
    required this.replacement,
  });

  /// The first line replaced (0-based).
  final int startLine;

  /// The line after the last one replaced.
  final int endLine;

  /// What the lines hold when the edit was made.
  final String expected;

  /// What they become.
  final String replacement;

  @override
  String toString() => 'MdLineEdit($startLine..$endLine)';
}

/// Why a line edit was refused.
enum MdEditRefusal {
  /// The lines are not in the file (any more).
  outOfRange,

  /// The file changed since it was shown.
  changed,
}

/// [fileText] with [edit] applied, or why not: the extension's
/// `applyMdLineEdit` (`src/utils/markdownBrowserEdits.ts`). A CRLF file keeps
/// its line endings; the comparison ignores them.
({String? text, MdEditRefusal? refusal}) applyMdLineEdit(
  String fileText,
  MdLineEdit edit,
) {
  final eol = fileText.contains('\r\n') ? '\r\n' : '\n';
  final lines = fileText.split(RegExp(r'\r?\n'));
  if (edit.startLine < 0 ||
      edit.endLine < edit.startLine ||
      edit.endLine > lines.length) {
    return (text: null, refusal: MdEditRefusal.outOfRange);
  }
  final current = lines.sublist(edit.startLine, edit.endLine).join('\n');
  if (current != edit.expected.replaceAll('\r\n', '\n')) {
    return (text: null, refusal: MdEditRefusal.changed);
  }
  final replacement = edit.replacement
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .split('\n');
  return (
    text: [
      ...lines.sublist(0, edit.startLine),
      ...replacement,
      ...lines.sublist(edit.endLine),
    ].join(eol),
    refusal: null,
  );
}

// ---------------------------------------------------------------------------
// Answers (mdQuestions.js).
// ---------------------------------------------------------------------------

/// The team answer's marker: `**Answer:**`, with its change time
/// `**Answer (2026-11-07T14:05+01:00):**`.
final mdbAnswerMarkerRe = RegExp(
  r'\*\*Answer(?: \(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})\))?:\*\*',
);

const _answerMarker = '**Answer:**';

final _quotePrefix = RegExp(r'^\s*(?:>\s?)+');
final _blockStart = RegExp(r'^\s*(?:[-*+]\s|\d+[.)]\s|#|```|~~~|\||>)');

/// A proposed-answer line: `**Proposed answer** (<source>, <date>): text`.
final mdbProposedAnswer = RegExp(
  r'^\s*(?:>\s?)*\*\*Proposed answer\*\*\s*\(([^,()]*),\s*([^()]*)\):\s*(.*)$',
);

/// The first answer marker in [text] from [from]: where it starts and ends.
({int at, int end})? mdbFindAnswerMarker(String text, [int from = 0]) {
  final m = mdbAnswerMarkerRe.allMatches(text, from).firstOrNull;
  return m == null ? null : (at: m.start, end: m.end);
}

/// The last answer marker in [text].
({int at, int end})? mdbLastAnswerMarker(String text) {
  ({int at, int end})? last;
  for (
    var f = mdbFindAnswerMarker(text);
    f != null;
    f = mdbFindAnswerMarker(text, f.end)
  ) {
    last = f;
  }
  return last;
}

/// Every answer marker of [text] outside fenced code: its line and the
/// column after it.
List<({int line, int column})> mdbAnswerMarkers(String text) {
  final lines = text.replaceAll(RegExp(r'\r\n|\r'), '\n').split('\n');
  final out = <({int line, int column})>[];
  String? fence;
  for (var i = 0; i < lines.length; i++) {
    final m = RegExp(r'^\s{0,3}(`{3,}|~{3,})').firstMatch(lines[i]);
    if (m != null) {
      if (fence == null) {
        fence = m.group(1)![0];
        continue;
      }
      if (fence == m.group(1)![0]) {
        fence = null;
        continue;
      }
    }
    if (fence != null) continue;
    var from = 0;
    while (true) {
      final found = mdbFindAnswerMarker(lines[i], from);
      if (found == null) break;
      out.add((line: i, column: found.end));
      from = found.end;
    }
  }
  return out;
}

/// The number of `>` of [line]'s quote prefix.
int mdbQuoteDepth(String line) {
  final m = _quotePrefix.firstMatch(line);
  return m == null ? 0 : '>'.allMatches(m.group(0)!).length;
}

/// The answer after the marker ending at [column] of [line]: its text and
/// the line after it.
({String text, int endLine}) mdbAnswerAt(
  List<String> lines,
  int line,
  int column,
) {
  final rest = lines[line].substring(column);
  final next = mdbFindAnswerMarker(rest);
  if (next != null) {
    return (text: rest.substring(0, next.at).trim(), endLine: line + 1);
  }
  final parts = [rest.trim()];
  final depth = mdbQuoteDepth(lines[line]);
  var end = line + 1;
  for (; end < lines.length; end++) {
    final l = lines[end];
    if (mdbFindAnswerMarker(l) != null ||
        l.trim().isEmpty ||
        mdbProposedAnswer.hasMatch(l)) {
      break;
    }
    if (depth > 0) {
      if (mdbQuoteDepth(l) != depth) break;
      final body = l.replaceFirst(_quotePrefix, '');
      if (body.trim().isEmpty) break;
      parts.add(body.trim());
    } else {
      if (_blockStart.hasMatch(l)) break;
      parts.add(l.trim());
    }
  }
  return (
    text: parts.join('\n').replaceFirst(RegExp(r'^\n+'), ''),
    endLine: end,
  );
}

/// The line holding [answer] written after the marker ending at [column]
/// of [line] (several lines under the same quote), the marker recording
/// the change time [at] when given.
String mdbWriteAnswer(
  List<String> lines,
  int line,
  int column,
  String answer, [
  String? at,
]) {
  final text = lines[line];
  var head = text.substring(0, column);
  final answerLines = answer
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (at != null && at.isNotEmpty) {
    final marker = RegExp(r'\*\*Answer(?: \([^()]*\))?:\*\*$').firstMatch(head);
    if (marker != null) {
      head =
          head.substring(0, marker.start) +
          (answerLines.isNotEmpty ? '**Answer ($at):**' : _answerMarker);
    }
  }
  final rest = text.substring(column);
  final next = mdbFindAnswerMarker(rest);
  if (next != null) {
    return '$head${answerLines.isNotEmpty ? ' ${answerLines.join(' ')}' : ''}'
        ' ${rest.substring(next.at)}';
  }
  if (answerLines.isEmpty) return head;
  final quote = _quotePrefix.firstMatch(text);
  final prefix = quote == null
      ? ''
      : quote.group(0)!.replaceFirst(RegExp(r'\s*$'), ' ');
  return [
    '$head ${answerLines.first}',
    for (final l in answerLines.skip(1)) '$prefix$l',
  ].join('\n');
}

/// The answer of option [letter].
String mdbOptionAnswer(String letter) => '($letter)';

/// The proposed answer starting on [line], or null.
({String source, String date, String text, int line, int endLine})?
mdbProposedAnswerAt(List<String> lines, int line) {
  if (line < 0 || line >= lines.length) return null;
  final m = mdbProposedAnswer.firstMatch(lines[line]);
  if (m == null) return null;
  final parts = [m.group(3)!.trim()];
  final depth = mdbQuoteDepth(lines[line]);
  var end = line + 1;
  for (; end < lines.length; end++) {
    final l = lines[end];
    if (mdbFindAnswerMarker(l) != null ||
        l.trim().isEmpty ||
        mdbProposedAnswer.hasMatch(l)) {
      break;
    }
    if (depth > 0) {
      if (mdbQuoteDepth(l) != depth) break;
      final body = l.replaceFirst(_quotePrefix, '');
      if (body.trim().isEmpty) break;
      parts.add(body.trim());
    } else {
      if (_blockStart.hasMatch(l)) break;
      parts.add(l.trim());
    }
  }
  return (
    source: m.group(1)!.trim(),
    date: m.group(2)!.trim(),
    text: parts.join('\n'),
    line: line,
    endLine: end,
  );
}

/// What settling the proposed answer on [proposalLine] does: `accept`
/// writes it (or [text], the proposal as edited) into the question's answer
/// and removes it; otherwise (discard) it goes with the bare line before
/// it, the answer kept. Null when no proposal starts there or no answer is
/// found right above it.
MdLineEdit? mdbProposalEdit(
  List<String> lines,
  int proposalLine,
  bool accept, {
  String? text,
  String? at,
}) {
  final prop = mdbProposedAnswerAt(lines, proposalLine);
  if (prop == null) return null;
  var last = proposalLine - 1;
  if (last >= 0 && RegExp(r'^\s*(?:>\s*)*$').hasMatch(lines[last])) last--;
  for (var i = last; i >= 0 && i > last - 60; i--) {
    final lastMarker = mdbLastAnswerMarker(lines[i]);
    if (lastMarker == null) continue;
    final column = lastMarker.end;
    final answer = mdbAnswerAt(lines, i, column);
    if (answer.endLine != last + 1) return null;
    final expected = lines.sublist(i, prop.endLine).join('\n');
    if (accept) {
      return MdLineEdit(
        startLine: i,
        endLine: prop.endLine,
        expected: expected,
        replacement: mdbWriteAnswer(lines, i, column, text ?? prop.text, at),
      );
    }
    return MdLineEdit(
      startLine: i,
      endLine: prop.endLine,
      expected: expected,
      replacement: lines.sublist(i, answer.endLine).join('\n'),
    );
  }
  return null;
}

// ---------------------------------------------------------------------------
// Comment blocks (blocks.js).
// ---------------------------------------------------------------------------

final _commentStart = RegExp(r'^ {0,3}> ?⬆️?');
final _quoteLine = RegExp(r'^ {0,3}> ?');
final _commentArrow = RegExp(r'^\s*⬆️?');

/// A change time, `2026-11-07T14:05+01:00`.
final mdbChangeTime = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$',
);

/// Whether [line] starts a comment block.
bool mdbIsCommentLine(String line) => _commentStart.hasMatch(line);

/// The comment block starting on [line]: its lines (end exclusive) and its
/// text without the `> ` prefixes; null when none starts there.
({int startLine, int endLine, String text})? mdbCommentAt(
  List<String> lines,
  int line,
) {
  if (line < 0 || line >= lines.length || !mdbIsCommentLine(lines[line])) {
    return null;
  }
  var end = line;
  final text = <String>[];
  while (end < lines.length && _quoteLine.hasMatch(lines[end])) {
    text.add(lines[end].replaceFirst(_quoteLine, ''));
    end++;
  }
  return (startLine: line, endLine: end, text: text.join('\n'));
}

/// The next free comment id: the highest `C-<n>` after a comment arrow plus
/// one, or [runtimeNext] (the TomSpecs runtime's next number in a SOM
/// document) when higher.
String mdbNextCommentId(String text, [int? runtimeNext]) {
  var max = 0;
  for (final m in RegExp(r'⬆️?\s*\*\*C-(\d+)\*\*').allMatches(text)) {
    final n = int.parse(m.group(1)!);
    if (n > max) max = n;
  }
  final next = max + 1;
  return 'C-${runtimeNext != null && runtimeNext > next ? runtimeNext : next}';
}

/// The author and change time a comment block's first line names in its
/// parentheses (each '' when not written).
({String author, String changedAt}) mdbCommentHeader(String line) {
  final m = RegExp(
    r'^ {0,3}> ?⬆️?\s*(?:\*\*C-\d+\*\*\s*)?\(([^()\n]*)\)\s*:',
  ).firstMatch(line);
  if (m == null) return (author: '', changedAt: '');
  final parts = m.group(1)!.split(',').map((p) => p.trim()).toList();
  final changedAt = mdbChangeTime.hasMatch(parts.last)
      ? parts.removeLast()
      : '';
  return (author: parts.join(', ').trim(), changedAt: changedAt);
}

/// A comment's text as written into the document: the arrow and an id at the
/// start ([nextId] when it has none), the author after the id when it names
/// none, the change time [at] after the author, every line under `> `; ''
/// when the text holds nothing but the header — no comment.
String mdbWriteComment(
  String text,
  String nextId, [
  String? author,
  String? at,
]) {
  final lines = text
      .replaceAll(RegExp(r'\r\n|\r'), '\n')
      .split('\n')
      .map((l) => l.replaceFirst(RegExp(r'\s+$'), ''))
      .toList();
  while (lines.isNotEmpty && lines.first.trim().isEmpty) {
    lines.removeAt(0);
  }
  while (lines.isNotEmpty && lines.last.trim().isEmpty) {
    lines.removeLast();
  }
  if (lines.isEmpty) return '';
  var first = lines.first.replaceFirst(RegExp(r'^\s+'), '');
  final arrow = _commentArrow.firstMatch(first);
  if (arrow == null) {
    first = '⬆️ **$nextId** $first';
  } else if (!RegExp(
    r'^\s*\*\*C-\d+\*\*',
  ).hasMatch(first.substring(arrow.end))) {
    final rest = first.substring(arrow.end).replaceFirst(RegExp(r'^\s*'), '');
    first =
        '${arrow.group(0)!.replaceFirst(RegExp(r'^\s*'), '')} **$nextId**'
        '${rest.isNotEmpty ? ' $rest' : ''}';
  }
  if ((author != null && author.isNotEmpty) || (at != null && at.isNotEmpty)) {
    final head = RegExp(
      r'^(\s*⬆️?\s*\*\*C-\d+\*\*)\s*(?:\(([^()\n]*)\)\s*(?=:))?([\s\S]*)$',
    ).firstMatch(first);
    if (head != null) {
      final named = head.group(2) != null
          ? mdbCommentHeader('> ${head.group(1)} (${head.group(2)}):')
          : (author: '', changedAt: '');
      final parts = <String>[];
      final who = head.group(2) != null ? named.author : (author ?? '');
      if (who.isNotEmpty) parts.add(who);
      final when = (at != null && at.isNotEmpty) ? at : named.changedAt;
      if (when.isNotEmpty) parts.add(when);
      final tail = head.group(3)!.replaceFirst(RegExp(r'^:\s*'), '');
      first =
          '${head.group(1)}${parts.isNotEmpty ? ' (${parts.join(', ')})' : ''}:'
          '${tail.isNotEmpty ? ' $tail' : ''}';
    }
  }
  lines[0] = first;
  final body = first
      .replaceFirst(_commentArrow, '')
      .replaceFirst(RegExp(r'^\s*\*\*C-\d+\*\*'), '')
      .replaceFirst(RegExp(r'^\s*\([^)]*\)'), '')
      .replaceFirst(RegExp(r'^\s*:'), '')
      .trim();
  if (body.isEmpty && lines.skip(1).every((l) => l.trim().isEmpty)) return '';
  return lines.map((l) => l.isEmpty ? '>' : '> $l').join('\n');
}
