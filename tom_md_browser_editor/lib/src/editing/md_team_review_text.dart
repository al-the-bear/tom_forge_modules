// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The team review notation's edits (SOM §11.9.8) as the VS Code
/// extension's MD Browser page makes them (`media/markdownBrowser/
/// teamReview.js`): the members' individual answers above a team answer,
/// the option most of them chose, the `open:` summary of their positions,
/// a conflict block read from its lines, and the edit a choice makes —
/// an alternative, the base or a rewrite written into the text with the
/// block removed (as the runtime applies a decision), or `open:` written on
/// the block's decision line. A byte port: the same inputs give the same
/// edits. Line numbers are 0-based; an edit's `endLine` is exclusive.
library;

import 'md_review_text.dart';

/// An individual answer line, `**Answer (alice, bob):** (a) because …`.
final _individualAnswer = RegExp(
  r'^\s*(?:>\s?)*\*\*Answer \(([^()]*)\):\*\*\s?(.*)$',
);
final _time = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$');
final _letter = RegExp(r'^\s*\*{0,2}\(([a-z])\)\*{0,2}');

/// A member's answer to a question of a merged round.
class MdIndividualAnswer {
  /// The answer on [line] by [members].
  const MdIndividualAnswer(this.line, this.members, this.answer, this.letter);

  /// Its line.
  final int line;

  /// The members who gave it.
  final List<String> members;

  /// The answer (continuation lines kept).
  final String answer;

  /// The option letter it starts with, or ''.
  final String letter;
}

/// The individual answers of the question whose team `**Answer:**` is on
/// [teamLine]: the `**Answer (<ids>):**` lines above it in the same quote
/// block, in order.
List<MdIndividualAnswer> mdbIndividualAnswers(
  List<String> lines,
  int teamLine,
) {
  final out = <MdIndividualAnswer>[];
  var head = teamLine - 1;
  while (head >= 0 &&
      RegExp(r'^\s*>').hasMatch(lines[head]) &&
      !lines[head].contains('**❓')) {
    head--;
  }
  for (var i = head < 0 ? 0 : head; i < teamLine; i++) {
    final m = _individualAnswer.firstMatch(i < lines.length ? lines[i] : '');
    if (m == null) continue;
    final parts = [
      for (final p in m.group(1)!.split(','))
        if (p.trim().isNotEmpty) p.trim(),
    ];
    if (parts.isNotEmpty && _time.hasMatch(parts.last)) parts.removeLast();
    if (parts.isEmpty) continue;
    final text = [m.group(2)!];
    for (var k = i + 1; k < teamLine; k++) {
      final line = k < lines.length ? lines[k] : '';
      final inner = line.replaceFirst(RegExp(r'^\s*(?:>\s?)*'), '');
      if (!RegExp(r'^\s*>').hasMatch(line) ||
          inner.trim().isEmpty ||
          inner.startsWith('**Answer')) {
        break;
      }
      text.add(inner);
    }
    final answer = text.join('\n').trim();
    final letter = _letter.firstMatch(answer);
    out.add(MdIndividualAnswer(i, parts, answer, letter?.group(1) ?? ''));
  }
  return out;
}

/// The option most members chose, counting every member of a shared line;
/// '' when nobody chose an option or two options tie for the most.
String mdbMostChosen(List<MdIndividualAnswer> answers) {
  final votes = <String, int>{};
  for (final a in answers) {
    if (a.letter.isNotEmpty) {
      votes[a.letter] = (votes[a.letter] ?? 0) + a.members.length;
    }
  }
  var best = '';
  var most = 0;
  var tie = false;
  for (final letter in votes.keys.toList()..sort()) {
    if (votes[letter]! > most) {
      best = letter;
      most = votes[letter]!;
      tie = false;
    } else if (votes[letter] == most) {
      tie = true;
    }
  }
  return tie ? '' : best;
}

/// The summary an `open:` answer starts from: every member's position, by
/// display name ([names]: member id → name).
String mdbOpenSummary(
  List<MdIndividualAnswer> answers,
  Map<String, String> names,
) {
  final parts = [
    for (final a in answers)
      '${a.members.map((id) => names[id] ?? id).join(', ')} '
          '${a.answer.replaceAll(RegExp(r'\s*\n\s*'), ' ')}',
  ];
  return 'open: ${parts.join('; ')}';
}

/// A conflict block's header line: `> ⚖️ **X-3 — topic:** text`.
final mdbConflictHead = RegExp(
  r'^\s*>\s?⚖️?\s*\*\*(X-[1-9][0-9]*) — (.+?):\*\*\s?(.*)$',
);
final _alternative = RegExp(
  r'^- \(([a-z]|base)\)\s?(?:\*\*([a-z0-9_, ]+):\*\*\s?)?(.*)$',
);
const _structuralTopics = {'Item removed', 'Item moved', 'Headline changed'};

/// An alternative of a conflict block.
class MdConflictAlternative {
  /// Alternative [letter] by [members].
  const MdConflictAlternative(this.letter, this.members, this.text);

  /// Its letter.
  final String letter;

  /// The members who wrote it.
  final List<String> members;

  /// Its text.
  final String text;
}

/// A conflict block read from its lines.
class MdConflict {
  /// A conflict.
  const MdConflict({
    required this.id,
    required this.topic,
    required this.text,
    required this.base,
    required this.alternatives,
    required this.decision,
    required this.decisionLine,
    required this.startLine,
    required this.endLine,
    required this.structural,
  });

  /// `X-<n>`.
  final String id;

  /// Its topic.
  final String topic;

  /// What it is about (the place, e.g. `Limits, paragraph 1`).
  final String text;

  /// The base text.
  final String base;

  /// The lettered alternatives.
  final List<MdConflictAlternative> alternatives;

  /// The decision written, or ''.
  final String decision;

  /// The decision's line, or -1 when the block has none.
  final int decisionLine;

  /// The block's first line.
  final int startLine;

  /// The line after the block.
  final int endLine;

  /// Whether a structural conflict (its decision is not a text).
  final bool structural;

  /// Whether it is still to be decided (no decision, or `open:`).
  bool get unresolved =>
      decision.isEmpty ||
      RegExp(r'^open:', caseSensitive: false).hasMatch(decision);
}

String _unquote(String line) => line.replaceFirst(RegExp(r'^\s*>\s?'), '');

/// The conflict block that opens on [line], or null.
MdConflict? mdbConflictAt(List<String> lines, int line) {
  final head = mdbConflictHead.firstMatch(
    line < lines.length ? lines[line] : '',
  );
  if (head == null) return null;
  var end = line + 1;
  while (end < lines.length && RegExp(r'^\s*>').hasMatch(lines[end])) {
    end++;
  }
  List<String>? baseParts;
  final alternatives = <(String, List<String>, List<String>)>[];
  var decision = '';
  var decisionLine = -1;
  List<String>? current;
  for (var i = line + 1; i < end; i++) {
    final inner = _unquote(lines[i]);
    if (inner.startsWith('**Decision:**')) {
      decisionLine = i;
      final d = [inner.replaceFirst(RegExp(r'^\*\*Decision:\*\*\s?'), '')];
      for (var k = i + 1; k < end; k++) {
        d.add(_unquote(lines[k]));
      }
      decision = d.join('\n').trim();
      break;
    }
    final alt = _alternative.firstMatch(inner);
    if (alt != null) {
      if (alt.group(1) == 'base') {
        baseParts = [alt.group(3)!];
        current = baseParts;
      } else {
        final parts = [alt.group(3)!];
        alternatives.add((
          alt.group(1)!,
          [
            for (final x in (alt.group(2) ?? '').split(','))
              if (x.trim().isNotEmpty) x.trim(),
          ],
          parts,
        ));
        current = parts;
      }
      continue;
    }
    if (current != null && RegExp(r'^\s+\S').hasMatch(inner)) {
      current.add(inner.replaceFirst(RegExp(r'^\s{2}'), ''));
      continue;
    }
    current = null;
  }
  return MdConflict(
    id: head.group(1)!,
    topic: head.group(2)!,
    text: head.group(3)!.trim(),
    base: baseParts?.join('\n') ?? '',
    alternatives: [
      for (final (letter, members, parts) in alternatives)
        MdConflictAlternative(letter, members, parts.join('\n')),
    ],
    decision: decision,
    decisionLine: decisionLine,
    startLine: line,
    endLine: end,
    structural: _structuralTopics.contains(head.group(2)),
  );
}

/// What a conflict is decided with.
class MdConflictChoice {
  /// Alternative [letter] (`base` for the base).
  const MdConflictChoice.letter(String this.letter) : text = null, open = null;

  /// The text written by hand.
  const MdConflictChoice.rewrite(String this.text) : letter = null, open = null;

  /// Handed back undecided: `open: …` on the decision line.
  const MdConflictChoice.open(String this.open) : letter = null, text = null;

  /// The alternative's letter, `base`, or null.
  final String? letter;

  /// The rewritten text, or null.
  final String? text;

  /// The `open:` decision, or null.
  final String? open;
}

/// The text [choice] stands for: an alternative's, the base, or the text
/// written by hand; null when it names no alternative.
String? mdbConflictChosenText(MdConflict conflict, MdConflictChoice choice) {
  if (choice.text != null) return choice.text;
  if (choice.letter == 'base') return conflict.base;
  for (final a in conflict.alternatives) {
    if (a.letter == choice.letter) return a.text;
  }
  return null;
}

/// Whether a paragraph starting on [line] is an annotation block (a
/// comment, a question, a conflict).
bool mdbIsAnnotationLine(String line) => RegExp(
  r'^\s*>\s?(?:⬆️|⚖️|\*\*❓|\*\*[A-Z][A-Z0-9]*(?:-[A-Za-z0-9À-ɏ]+)*-\d+ (?:★ )?—)',
).hasMatch(line);

/// The edit deciding [conflict] with [choice], as the page makes it: the
/// chosen text replaces the text paragraph directly before the block (a
/// whole value: the run of text paragraphs up to it) and the block goes with
/// the blank line after it; a structural conflict, one about another value,
/// and `open:` set the decision line instead ([MdConflictEdit.decisionOnly]).
/// Null when the choice names no alternative.
MdConflictEdit? mdbConflictEdit(
  List<String> lines,
  MdConflict conflict,
  MdConflictChoice choice,
) {
  if (choice.open != null) {
    final o = choice.open!.trim();
    return mdbDecisionLineEdit(lines, conflict, o.isEmpty ? 'open:' : o);
  }
  final chosen = mdbConflictChosenText(conflict, choice);
  if (chosen == null) return null;
  final paragraphNamed = RegExp(r', paragraph \d+$').hasMatch(conflict.text);
  final elsewhere =
      conflict.structural ||
      RegExp(r'^\S+ \S+$').hasMatch(conflict.text) && !paragraphNamed;
  if (elsewhere) {
    return mdbDecisionLineEdit(
      lines,
      conflict,
      choice.text ?? '(${choice.letter})',
    );
  }
  bool heading(String l) => RegExp(r'^#{1,6}\s').hasMatch(l);
  final paragraphs = <(int, int)>[];
  var k = conflict.startLine - 1;
  while (k >= 0 && !heading(lines[k])) {
    if (lines[k].trim().isEmpty) {
      k--;
      continue;
    }
    final last = k;
    while (k - 1 >= 0 &&
        lines[k - 1].trim().isNotEmpty &&
        !heading(lines[k - 1])) {
      k--;
    }
    paragraphs.insert(0, (k, last));
    k--;
  }
  final texts = [
    for (final p in paragraphs)
      if (!mdbIsAnnotationLine(lines[p.$1])) p,
  ];
  final blockEnd =
      conflict.endLine < lines.length && lines[conflict.endLine].trim().isEmpty
      ? conflict.endLine + 1
      : conflict.endLine;
  int? from;
  int? to;
  if (!paragraphNamed) {
    final run = <(int, int)>[];
    for (
      var r = paragraphs.length - 1;
      r >= 0 && !mdbIsAnnotationLine(lines[paragraphs[r].$1]);
      r--
    ) {
      run.insert(0, paragraphs[r]);
    }
    if (run.isNotEmpty) {
      from = run.first.$1;
      to = run.last.$2;
    }
  } else if (texts.isNotEmpty) {
    from = texts.last.$1;
    to = texts.last.$2;
  }
  final startLine = from ?? conflict.startLine;
  final kept = from == null
      ? const <String>[]
      : lines.sublist(to! + 1, conflict.startLine);
  final replacement = from == null
      ? [...chosen.split('\n'), '']
      : [...chosen.split('\n'), ...kept];
  while (replacement.isNotEmpty &&
      from != null &&
      blockEnd >= lines.length &&
      replacement.last.trim().isEmpty) {
    replacement.removeLast();
  }
  return MdConflictEdit(
    MdLineEdit(
      startLine: startLine,
      endLine: blockEnd,
      expected: lines.sublist(startLine, blockEnd).join('\n'),
      replacement: replacement.join('\n'),
    ),
    decisionOnly: false,
  );
}

/// An edit deciding a conflict.
class MdConflictEdit {
  /// [edit], writing only the decision line when [decisionOnly].
  const MdConflictEdit(this.edit, {required this.decisionOnly});

  /// The line edit.
  final MdLineEdit edit;

  /// Whether only the decision line is written (the block stays; the
  /// runtime applies it when the annotations are removed).
  final bool decisionOnly;
}

/// The edit writing [decision] on [conflict]'s `**Decision:**` line (added
/// when the block has none), the block otherwise kept.
MdConflictEdit mdbDecisionLineEdit(
  List<String> lines,
  MdConflict conflict,
  String decision,
) {
  final written = decision.split('\n');
  final block = [
    '> **Decision:** ${written.first}',
    for (final l in written.skip(1)) l.isNotEmpty ? '> $l' : '>',
  ];
  if (conflict.decisionLine < 0) {
    return MdConflictEdit(
      MdLineEdit(
        startLine: conflict.endLine,
        endLine: conflict.endLine,
        expected: '',
        replacement: '${['>', ...block].join('\n')}\n',
      ),
      decisionOnly: true,
    );
  }
  return MdConflictEdit(
    MdLineEdit(
      startLine: conflict.decisionLine,
      endLine: conflict.endLine,
      expected: lines
          .sublist(conflict.decisionLine, conflict.endLine)
          .join('\n'),
      replacement: block.join('\n'),
    ),
    decisionOnly: true,
  );
}
