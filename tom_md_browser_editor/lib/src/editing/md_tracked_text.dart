// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Track changes: a block's text edited with every typed change kept as a
/// change of its author (SOM §11.9.3, §11.9.8, §11.9.10).
///
/// While typing the text is held character by character, as an office
/// application shows tracked changes: removed text stays where it was, struck
/// through; typed text is added after it. Written, each stretch of the
/// author's own changes goes through the runtime's `markChangeText` against
/// the text before them — so a change is marked by whole words, nothing in
/// code is marked, and typing on in the author's own mark updates that mark
/// — and is signed with the author's attribution token. Another author's
/// mark stays as written; a change typed inside it becomes the author's own
/// mark beside it (marks do not nest).
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show markChangeText;

/// What a character of the text being edited is.
enum MdTrackKind {
  /// Text of the document, unchanged.
  plain,

  /// Text added by a change.
  inserted,

  /// Text removed by a change (still shown, struck through).
  deleted,

  /// Part of a mark that is not a change (a comment, a highlight, a
  /// token), shown as written and not edited.
  opaque,
}

/// One character of the text being edited.
class _Unit {
  const _Unit(this.char, this.kind, {this.mark = -1, this.code = false});

  /// The character (a UTF-16 code unit, as the text field counts).
  final String char;

  final MdTrackKind kind;

  /// The index of the written mark it belongs to, another author's change
  /// or an opaque mark; -1 for plain text and the author's own changes.
  final int mark;

  /// Whether it is code (a fenced block, a code span): never marked.
  final bool code;

  bool get own => mark < 0 && kind != MdTrackKind.plain;

  _Unit turned(MdTrackKind k, {int mark = -1}) =>
      _Unit(char, k, mark: mark, code: code);
}

/// A written mark of the original text: another author's change or an
/// opaque mark.
class _Written {
  const _Written(this.markup, this.kind, this.token, this.authors);

  /// The mark as written, with its tokens.
  final String markup;

  /// `++`, `--`, `~~`, or null for an opaque mark.
  final String? kind;

  /// Its attribution and change-item tokens (`{@…}{#…}`), as written.
  final String token;

  /// The members its attribution token names.
  final List<String> authors;
}

/// A run of characters of one kind and author, for showing them.
class MdTrackRun {
  /// The run [start]..[end] of [kind], by [author].
  const MdTrackRun(this.start, this.end, this.kind, this.author);

  /// Where it starts in the shown text.
  final int start;

  /// Where it ends.
  final int end;

  /// What it is.
  final MdTrackKind kind;

  /// Whose change it is (the first member its token names), or null.
  final String? author;
}

final _markScan = RegExp(
  r'(?:\{\+\+([\s\S]*?)\+\+\}|\{--([\s\S]*?)--\}|\{~~([\s\S]*?)~>([\s\S]*?)~~\}'
  r'|\{==[\s\S]*?==\}(?:\{>>[\s\S]*?<<\})?|\{>>[\s\S]*?<<\}|\{@[^{}\n]*\})'
  r'((?:\{@[^}\n]*\})?(?:\{#[^}\n]*\})?)',
);

final _changeScan = RegExp(
  r'\{\+\+[\s\S]*?\+\+\}|\{--[\s\S]*?--\}|\{~~[\s\S]*?~~\}',
);

/// Which characters of [text] are code: fenced blocks (fences included)
/// and code spans.
List<bool> mdCodeMask(String text) {
  final mask = List<bool>.filled(text.length, false);
  var fence = false;
  var at = 0;
  for (final line in text.split('\n')) {
    final isFence = RegExp(r'^\s{0,3}(`{3,}|~{3,})').hasMatch(line);
    if (isFence || fence) {
      mask.fillRange(at, at + line.length, true);
      if (isFence) fence = !fence;
    } else {
      for (final m in RegExp(r'(`+)[\s\S]*?\1').allMatches(line)) {
        mask.fillRange(at + m.start, at + m.end, true);
      }
    }
    at += line.length + 1;
  }
  return mask;
}

/// The members an attribution token (`{@alice,bob +carol 2026-…}{#…}`) names
/// as its authors; votes and the time are left out.
List<String> _authorsOf(String token) {
  final m = RegExp(r'\{@([^}\n]*)\}').firstMatch(token);
  if (m == null) return const [];
  return [
    for (final w in m.group(1)!.trim().split(RegExp(r'\s+')))
      if (w.isNotEmpty &&
          !w.startsWith('+') &&
          !w.startsWith('-') &&
          !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(w))
        ...w.split(',').where((a) => a.isNotEmpty),
  ];
}

/// A block's text under track changes, as it is being edited.
class MdTrackedText {
  MdTrackedText._(this.author, this._units, this._written);

  /// [source] (a block's text, its marks written) to be edited by [author]
  /// (a review member id, or null): the author's own change marks are open
  /// to typing on; every other mark is another author's or opaque.
  factory MdTrackedText.parse(String source, {String? author}) {
    final code = mdCodeMask(source);
    final units = <_Unit>[];
    final written = <_Written>[];
    void plain(int from, int to) {
      for (var i = from; i < to; i++) {
        units.add(_Unit(source[i], MdTrackKind.plain, code: code[i]));
      }
    }

    var at = 0;
    for (final m in _markScan.allMatches(source)) {
      if (code[m.start]) continue;
      plain(at, m.start);
      at = m.end;
      final token = m.group(5) ?? '';
      final authors = _authorsOf(token);
      final change = m.group(1) != null
          ? '++'
          : m.group(2) != null
          ? '--'
          : m.group(3) != null
          ? '~~'
          : null;
      final isOwn =
          change != null &&
          author != null &&
          authors.length == 1 &&
          authors.single == author &&
          !token.contains('{#') &&
          !RegExp(r'\{@[^}]*\s[+-]').hasMatch(token);
      final index = isOwn ? -1 : written.length;
      if (!isOwn) {
        written.add(_Written(m.group(0)!, change, token, authors));
      }
      void run(String text, MdTrackKind kind) {
        for (final c in text.trim().split('')) {
          if (c.isNotEmpty) units.add(_Unit(c, kind, mark: index));
        }
      }

      switch (change) {
        case '++':
          run(m.group(1)!, MdTrackKind.inserted);
        case '--':
          run(m.group(2)!, MdTrackKind.deleted);
        case '~~':
          run(m.group(3)!, MdTrackKind.deleted);
          run(m.group(4)!, MdTrackKind.inserted);
        default:
          for (final c in m.group(0)!.split('')) {
            units.add(_Unit(c, MdTrackKind.opaque, mark: index));
          }
      }
    }
    plain(at, source.length);
    return MdTrackedText._(author, units, written);
  }

  /// The member the typed changes are attributed to, or null.
  final String? author;

  List<_Unit> _units;
  final List<_Written> _written;

  /// The text shown while editing: what is there and what is removed.
  String get display => _units.map((u) => u.char).join();

  /// The text with every change taken.
  String get accepted => _units
      .where((u) => u.kind != MdTrackKind.deleted)
      .map((u) => u.char)
      .join();

  /// The runs of the shown text, for colouring them.
  List<MdTrackRun> get runs {
    final out = <MdTrackRun>[];
    var i = 0;
    while (i < _units.length) {
      final u = _units[i];
      var j = i + 1;
      while (j < _units.length &&
          _units[j].kind == u.kind &&
          _units[j].mark == u.mark) {
        j++;
      }
      out.add(MdTrackRun(i, j, u.kind, _authorOf(u)));
      i = j;
    }
    return out;
  }

  String? _authorOf(_Unit u) {
    if (u.kind == MdTrackKind.plain) return null;
    if (u.mark < 0) return author;
    final a = _written[u.mark].authors;
    return a.isEmpty ? null : a.first;
  }

  /// Whether the text holds any change.
  bool get hasChanges => _units.any(
    (u) => u.kind == MdTrackKind.inserted || u.kind == MdTrackKind.deleted,
  );

  /// The shown text's [start]..[end] replaced by [typed], as typing does:
  /// text there is removed (kept, struck through) — the author's own added
  /// text goes; [typed] is added after it as the author's. In code the change
  /// is made, not tracked. Answers where the caret goes, or null when the
  /// change touches a mark that is not a change (it is not made).
  int? replace(int start, int end, String typed) {
    if (start < 0 || end > _units.length || start > end) return null;
    bool opaqueAt(int i) =>
        i >= 0 && i < _units.length && _units[i].kind == MdTrackKind.opaque;
    if (_units.sublist(start, end).any((u) => u.kind == MdTrackKind.opaque)) {
      return null;
    }
    if (opaqueAt(start - 1) &&
        opaqueAt(start) &&
        _units[start - 1].mark == _units[start].mark) {
      return null;
    }
    final inCode = _inCode(start, end);
    final kept = <_Unit>[];
    var dropped = 0;
    for (final u in _units.sublist(start, end)) {
      if (inCode || u.code) {
        if (u.kind == MdTrackKind.deleted) kept.add(u);
        continue;
      }
      switch (u.kind) {
        case MdTrackKind.plain:
          kept.add(u.turned(MdTrackKind.deleted));
        case MdTrackKind.inserted:
          // The author's own added text goes; another author's added text
          // is removed by a change of the author's own beside the mark.
          if (u.mark >= 0) {
            kept.add(u.turned(MdTrackKind.deleted));
          } else {
            dropped++;
          }
        case MdTrackKind.deleted:
        case MdTrackKind.opaque:
          kept.add(u);
      }
    }
    final added = [
      for (final c in typed.split(''))
        if (c.isNotEmpty)
          inCode
              ? _Unit(c, MdTrackKind.plain, code: true)
              : _Unit(c, MdTrackKind.inserted),
    ];
    var rest = _units.sublist(end);
    // The author's own added text gone from between two spaces: one of
    // them goes too, as it would had the text never been added.
    if (dropped > 0 &&
        kept.isEmpty &&
        added.isEmpty &&
        start > 0 &&
        _isSpace(_units[start - 1]) &&
        rest.isNotEmpty &&
        _isSpace(rest.first)) {
      rest = rest.sublist(1);
    }
    _units = [..._units.sublist(0, start), ...kept, ...added, ...rest];
    // A deletion leaves the caret before what it struck through.
    return typed.isEmpty ? start : start + kept.length + added.length;
  }

  static bool _isSpace(_Unit u) =>
      u.kind == MdTrackKind.plain && (u.char == ' ' || u.char == '\t');

  /// Whether a change at [start]..[end] is in code: inside a code span or a
  /// fenced block (both ends code, or the caret between two code
  /// characters).
  bool _inCode(int start, int end) {
    bool code(int i) => i >= 0 && i < _units.length && _units[i].code;
    if (start == end) return code(start - 1) && code(start);
    return code(start) && code(end - 1);
  }

  /// The text as written, every change of the author's marked by the
  /// runtime's `markChangeText` and signed with [token] (`{@alice <time>}`,
  /// or '' for none); other marks as written.
  ///
  /// A stretch of the author's own changes that shares its line with other
  /// marks is marked in that line (SOM §11.9.3, rule 7): the runtime gets
  /// the line's text written before it and the written marks after it up
  /// to the line break or the next own stretch, checks the stretch's marks
  /// there and never marks it with whole-line marks. A stretch is split at
  /// its unchanged line breaks, so only its first and last lines carry that
  /// context.
  String marked(String token) {
    final segments = <({bool own, List<_Unit> units, String? written})>[];
    var i = 0;
    while (i < _units.length) {
      final mark = _units[i].mark;
      var j = i;
      while (j < _units.length &&
          (mark < 0 ? _units[j].mark < 0 : _units[j].mark == mark)) {
        j++;
      }
      final units = _units.sublist(i, j);
      segments.add(
        mark < 0
            ? (own: true, units: units, written: null)
            : (own: false, units: units, written: _writtenMark(mark, units)),
      );
      i = j;
    }
    final out = StringBuffer();
    for (var k = 0; k < segments.length; k++) {
      final segment = segments[k];
      if (!segment.own) {
        out.write(segment.written);
        continue;
      }
      final lines = _lineParts(segment.units);
      for (var l = 0; l < lines.length; l++) {
        if (l > 0) out.write('\n');
        final written = out.toString();
        out.write(
          _ownStretch(
            lines[l],
            token,
            lineBefore: l == 0
                ? written.substring(written.lastIndexOf('\n') + 1)
                : '',
            lineAfter: l == lines.length - 1
                ? _writtenAfter(segments, k + 1)
                : '',
          ),
        );
      }
    }
    return out.toString();
  }

  /// [units] split at their unchanged line breaks (left out).
  static List<List<_Unit>> _lineParts(List<_Unit> units) {
    final parts = <List<_Unit>>[[]];
    for (final u in units) {
      if (u.char == '\n' && u.kind == MdTrackKind.plain) {
        parts.add([]);
      } else {
        parts.last.add(u);
      }
    }
    return parts;
  }

  /// The written marks from [segments] at [from] on, up to the next line
  /// break or the next own stretch: the line's text after an own stretch.
  static String _writtenAfter(
    List<({bool own, List<_Unit> units, String? written})> segments,
    int from,
  ) {
    final after = StringBuffer();
    for (var k = from; k < segments.length && !segments[k].own; k++) {
      final written = segments[k].written!;
      final eol = written.indexOf('\n');
      if (eol >= 0) {
        after.write(written.substring(0, eol));
        break;
      }
      after.write(written);
    }
    return after.toString();
  }

  /// A mark of the original, or the part of it left in [units]: as written
  /// when it is all there, else its parts as marks of their own.
  String _writtenMark(int index, List<_Unit> units) {
    final w = _written[index];
    final count = _units.where((u) => u.mark == index).length;
    final whole = units.length == count && _isUntouched(index, units);
    if (w.kind == null || whole) return w.markup;
    final del = units
        .where((u) => u.kind == MdTrackKind.deleted)
        .map((u) => u.char)
        .join();
    final ins = units
        .where((u) => u.kind == MdTrackKind.inserted)
        .map((u) => u.char)
        .join();
    // White space at the part's edges stays outside its mark.
    final all = units.map((u) => u.char).join();
    final lead = RegExp(r'^\s*').firstMatch(all)!.group(0)!;
    final trail = all.trim().isEmpty
        ? ''
        : RegExp(r'\s*$').firstMatch(all)!.group(0)!;
    final String mark;
    if (del.trim().isNotEmpty && ins.trim().isNotEmpty) {
      mark = '{~~ ${del.trim()} ~> ${ins.trim()} ~~}';
    } else if (ins.trim().isNotEmpty) {
      mark = '{++ ${ins.trim()} ++}';
    } else if (del.trim().isNotEmpty) {
      mark = '{-- ${del.trim()} --}';
    } else {
      return all;
    }
    return '$lead$mark${w.token}$trail';
  }

  bool _isUntouched(int index, List<_Unit> units) {
    final original = MdTrackedText.parse(_written[index].markup, author: null);
    final a = original._units.map((u) => '${u.kind.index}${u.char}').join();
    final b = units.map((u) => '${u.kind.index}${u.char}').join();
    return a == b;
  }

  /// A stretch of plain text and the author's own changes: the text before
  /// them against the text after them, marked by the runtime in its line —
  /// [lineBefore] and [lineAfter] are the line's text around it as written
  /// (empty for a stretch that is a whole line, which keeps the whole-line
  /// rules).
  static String _ownStretch(
    List<_Unit> units,
    String token, {
    String lineBefore = '',
    String lineAfter = '',
  }) {
    final before = _join(units, MdTrackKind.inserted);
    final after = _join(units, MdTrackKind.deleted);
    if (before == after) return after;
    final marked = markChangeText(
      before,
      after,
      before: lineBefore,
      after: lineAfter,
    ).text;
    if (token.isEmpty) return marked;
    final code = mdCodeMask(marked);
    final out = StringBuffer();
    var at = 0;
    for (final m in _changeScan.allMatches(marked)) {
      if (code[m.start]) continue;
      out
        ..write(marked.substring(at, m.end))
        ..write(token);
      at = m.end;
    }
    out.write(marked.substring(at));
    return out.toString();
  }

  /// The text of [units] without those of [left] kind: where text is left
  /// out between two spaces one of them goes (as the runtime takes or
  /// undoes a mark between words).
  static String _join(List<_Unit> units, MdTrackKind left) {
    const gap = '\u0000';
    final b = StringBuffer();
    var gapOpen = false;
    for (final u in units) {
      if (u.kind == left) {
        if (!gapOpen) b.write(gap);
        gapOpen = true;
        continue;
      }
      gapOpen = false;
      b.write(u.char);
    }
    return b
        .toString()
        .replaceAllMapped(
          RegExp('(^|[ \\t\\n])$gap+[ \\t]+'),
          (m) => m.group(1)!,
        )
        .replaceAll(RegExp('[ \\t]+$gap+(?=\\n|\$)'), '')
        .replaceAll(gap, '');
  }
}
