// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A Markdown document as the MD Browser shows it: its blocks with their
/// source lines, its headings with their ids and anchors, and its review
/// annotations as the TomSpecs runtime reads them.
library;

import 'package:flutter/foundation.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'md_browser_syntaxes.dart';
import 'md_browser_target.dart';

/// The content path a plain Markdown document is held under when the
/// runtime reads its annotations: the document is one value, so an
/// annotation's `line` is the file's line (0-based).
const kMdBrowserValuePath = 'MD';

/// The review annotations of a plain Markdown [text], in document order, as
/// the TomSpecs runtime lists them (SOM §11.9): questions, comments, inline
/// marks and conflict blocks, each with its 0-based line in [text]. This is
/// what a host computes its review-item list from;
/// [MdBrowserTarget.forAnnotations] makes the navigation targets of them.
List<SpecReviewAnnotation> mdBrowserAnnotations(String text) =>
    SpecReviewAnnotations(
      SpecDocument()..setContent(kMdBrowserValuePath, text),
    ).list();

/// What a block of the document is.
enum MdBlockKind {
  /// Markdown the parser renders: paragraphs, headings, lists, tables,
  /// code (a mermaid fence included), quotes.
  markdown,

  /// A question block (one or more questions).
  question,

  /// A comment paragraph (`> ⬆️ **C-n** (author, time): …`).
  comment,

  /// A conflict block of a merged round.
  conflict,

  /// Display math (`$$ … $$`).
  math,
}

/// One block: the lines of a runtime paragraph (SOM §11.9.1), a fence, or a
/// heading.
@immutable
class MdBrowserBlock {
  /// The block of [kind] over lines [startLine] to [endLine] (inclusive).
  const MdBrowserBlock({
    required this.kind,
    required this.startLine,
    required this.endLine,
    required this.text,
    this.heading,
    this.annotations = const [],
    this.marks = const [],
  });

  /// What it is.
  final MdBlockKind kind;

  /// Its first line (0-based).
  final int startLine;

  /// Its last line (0-based, inclusive).
  final int endLine;

  /// Its lines.
  final String text;

  /// The heading it is, or null.
  final MdBrowserHeading? heading;

  /// The question, comment or conflict annotations that start in it.
  final List<SpecReviewAnnotation> annotations;

  /// The targets of the inline marks in it, in order.
  final List<MdBrowserTarget> marks;

  /// The Markdown rendered for it: a heading as the MD Browser's host
  /// rewrites it (its SOM id taken out, at most six `#`), else [text].
  String get markdown {
    final h = heading;
    if (h == null || h.setext) return text;
    return '${'#' * (h.level > 6 ? 6 : h.level)} ${h.source}';
  }

  /// Whether [line] is one of its lines.
  bool holds(int line) => line >= startLine && line <= endLine;
}

/// A heading of the document.
@immutable
class MdBrowserHeading {
  /// The heading on [line] of [level] saying [text].
  const MdBrowserHeading({
    required this.line,
    required this.level,
    required this.text,
    required this.anchor,
    this.id,
    this.fullId = '',
    this.source = '',
    this.setext = false,
  });

  /// Its line (0-based).
  final int line;

  /// Its level: 1 to 6, deeper for a SOM document's deep headings
  /// (`#######`, `<div class="heading7">`).
  final int level;

  /// Its text, without markup.
  final String text;

  /// Its anchor id, GitHub's way (unique in the document).
  final String anchor;

  /// Its SOM section id (`<!--[SBP]-->`), or null.
  final String? id;

  /// Its dotted full id: the section ids of the headings it is under and its
  /// own (`SBP.STKG.TOENV`); empty without an id.
  final String fullId;

  /// Its Markdown after the `#`s, without the id comment.
  final String source;

  /// Whether it is a setext heading (underlined).
  final bool setext;

  /// What its heading line shows: the id badge, then the text.
  String get label => id == null ? text : '$id $text';

  /// Its navigation target.
  MdBrowserTarget get target => MdBrowserTarget.heading(line);

  @override
  bool operator ==(Object other) =>
      other is MdBrowserHeading &&
      other.line == line &&
      other.level == level &&
      other.text == text &&
      other.id == id;

  @override
  int get hashCode => Object.hash(line, level, text, id);

  @override
  String toString() => 'MdBrowserHeading($line, h$level, $label)';
}

/// A section reference found in a text: where, the ids it names, the line it
/// resolves to.
typedef MdSectionRef = ({int start, int end, List<String> ids, int line});

/// A document read for showing.
class MdBrowserDocument {
  MdBrowserDocument._(
    this.text,
    this.lines,
    this.blocks,
    this.headings,
    this.annotations,
    this.linkReferences,
    this._anchors,
    this._fullIds,
  );

  /// Reads [text].
  factory MdBrowserDocument.parse(String text) {
    final normalized = text.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    List<SpecReviewAnnotation> annotations;
    try {
      annotations = mdBrowserAnnotations(normalized);
    } on Object {
      // A document the runtime cannot read still shows, without its review
      // items; the reason surfaces where a host asks the runtime itself.
      annotations = const [];
    }
    final references = _linkReferences(lines);
    final markTargets = MdBrowserTarget.forAnnotations(
      annotations,
    ).where((t) => t.kind == MdBrowserItemKind.mark).toList();
    final blocks = <MdBrowserBlock>[];
    final headings = <MdBrowserHeading>[];
    final slugs = <String, int>{};
    final stack = <(int, String)>[];
    for (final (start, end, kind) in _chunks(lines)) {
      final heading = _heading(lines, start, end, slugs, stack, references);
      if (heading != null) headings.add(heading);
      blocks.add(
        MdBrowserBlock(
          kind: kind ?? _classify(lines, start, end, annotations),
          startLine: start,
          endLine: end,
          text: lines.sublist(start, end + 1).join('\n'),
          heading: heading,
          annotations: [
            for (final a in annotations)
              if (a.kind != SpecReviewAnnotationKind.mark &&
                  a.line >= start &&
                  a.line <= end)
                a,
          ],
          marks: [
            for (final t in markTargets)
              if (t.line >= start && t.line <= end) t,
          ],
        ),
      );
    }
    final anchors = <String, int>{};
    final fullIds = <(String, int)>[];
    for (final h in headings) {
      anchors.putIfAbsent(h.anchor, () => h.line);
      if (h.id != null) {
        anchors.putIfAbsent(h.id!.toLowerCase(), () => h.line);
        anchors.putIfAbsent(h.fullId.toLowerCase(), () => h.line);
        fullIds.add((h.fullId, h.line));
      }
      // An id written into the heading (`<a id="SBP"></a>`) is an anchor too.
      for (final m in _explicitId.allMatches(lines[h.line])) {
        anchors.putIfAbsent(m.group(1)!.toLowerCase(), () => h.line);
      }
    }
    _rowAnchors(lines, headings, anchors, fullIds);
    return MdBrowserDocument._(
      normalized,
      lines,
      List.unmodifiable(blocks),
      List.unmodifiable(headings),
      List.unmodifiable(annotations),
      references,
      anchors,
      fullIds,
    );
  }

  /// The text shown.
  final String text;

  /// Its lines.
  final List<String> lines;

  /// Its blocks, in order.
  final List<MdBrowserBlock> blocks;

  /// Its headings, in order.
  final List<MdBrowserHeading> headings;

  /// Its review annotations, as [mdBrowserAnnotations] lists them.
  final List<SpecReviewAnnotation> annotations;

  /// Whether it holds review marks: an inline mark, or a question, comment
  /// or conflict block.
  bool get holdsReviewMarks =>
      annotations.isNotEmpty || blocks.any((b) => b.marks.isNotEmpty);

  /// The link reference definitions of the whole document, so a block finds
  /// a definition written in another.
  final Map<String, md.LinkReference> linkReferences;

  /// Anchor (lower case) → the line it points at.
  final Map<String, int> _anchors;

  /// The dotted full ids of the headings, then of the anchored rows, each in
  /// document order, with their lines: a reference resolves to a heading
  /// before a row of the same id, as the MD Browser page resolves it.
  final List<(String, int)> _fullIds;

  static final _explicitId = RegExp(r'''\bid=["']([^"']+)["']''');

  /// The index of the block holding [line], or -1.
  int blockAt(int line) {
    var lo = 0, hi = blocks.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final b = blocks[mid];
      if (line < b.startLine) {
        hi = mid - 1;
      } else if (line > b.endLine) {
        lo = mid + 1;
      } else {
        return mid;
      }
    }
    return -1;
  }

  /// The heading [anchor] points at, or null.
  MdBrowserHeading? headingWithAnchor(String anchor) {
    final line = anchorLine(anchor);
    if (line == null) return null;
    for (final h in headings) {
      if (h.line == line) return h;
    }
    return null;
  }

  /// The line [anchor] points at: a heading (its GitHub id, its SOM id or
  /// full id, or an id written into it), or a record row anchored by its id
  /// (as the MD Browser page anchors them); null when none.
  int? anchorLine(String anchor) => _anchors[anchor.toLowerCase()];

  /// The section references in [text] that resolve in this document
  /// (`TERQ-REQU-CONFIRM-LATENCY`, `SBP > STKG`): ids of headings and
  /// anchored rows, as the MD Browser page links them. A single id needs
  /// five capital letters.
  List<MdSectionRef> sectionRefs(String text) {
    if (_fullIds.isEmpty) return const [];
    final out = <MdSectionRef>[];
    for (final m in _sectionRef.allMatches(text)) {
      final ids = m.group(0)!.split('>').map((s) => s.trim()).toList();
      if (ids.length == 1 &&
          RegExp('[A-Z]').allMatches(ids.single).length < 5) {
        continue;
      }
      final line = _resolve(ids);
      if (line != null) {
        out.add((start: m.start, end: m.end, ids: ids, line: line));
      }
    }
    return out;
  }

  static const _sectionId = '[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*';
  static final _sectionRef = RegExp(
    '(?<![A-Za-z0-9-])$_sectionId(?:[ \\t]*>[ \\t]*$_sectionId)*(?![A-Za-z0-9-])',
  );

  /// The first full id whose last segment is the last of [ids] and whose
  /// segments hold the outer ids in order; failing that, the first with that
  /// last segment.
  int? _resolve(List<String> ids) {
    final last = ids.last;
    int? fallback;
    for (final (full, line) in _fullIds) {
      final segs = full.split('.');
      if (segs.last != last) continue;
      fallback ??= line;
      var found = 0;
      for (var j = 0; j < segs.length - 1 && found < ids.length - 1; j++) {
        if (segs[j] == ids[found]) found++;
      }
      if (found == ids.length - 1) return line;
    }
    return fallback;
  }

  /// The block and, for a mark, its index among the block's marks that
  /// [target] addresses; null when the document has no such item.
  (int block, int? mark)? locate(MdBrowserTarget target) {
    switch (target.kind) {
      case MdBrowserItemKind.heading:
        if (!headings.any((h) => h.line == target.line)) return null;
        final b = blockAt(target.line);
        return b < 0 ? null : (b, null);
      case MdBrowserItemKind.mark:
        final b = blockAt(target.line);
        if (b < 0) return null;
        final k = blocks[b].marks.indexOf(target);
        return k < 0 ? null : (b, k);
      case MdBrowserItemKind.question ||
          MdBrowserItemKind.comment ||
          MdBrowserItemKind.conflict:
        final b = blockAt(target.line);
        if (b < 0) return null;
        final found = blocks[b].annotations.any(
          (a) => a.line == target.line && target.kind.matches(a.kind),
        );
        return found ? (b, null) : null;
    }
  }

  /// A document parser with this package's syntaxes and [references].
  static md.Document parser([Map<String, md.LinkReference>? references]) {
    final doc = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      inlineSyntaxes: mdBrowserInlineSyntaxes(),
      encodeHtml: false,
    );
    if (references != null) doc.linkReferences.addAll(references);
    return doc;
  }

  static Map<String, md.LinkReference> _linkReferences(List<String> lines) {
    final doc = parser();
    try {
      doc.parseLines(lines);
    } on Object {
      return const {};
    }
    return Map.of(doc.linkReferences);
  }

  static final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)');
  static final _atx = RegExp(r'^ {0,3}(#+)(?:[ \t]+(.*?))?[ \t]*$');
  static final _headingDiv = RegExp(
    r'^ {0,3}<div\s+class="heading(\d+)"[^>]*>(.*)</div>[ \t]*$',
  );
  static final _idComment = RegExp(
    r'^<!--\s*\[([^\]]+)\]((?:\s+[A-Za-z][\w-]*="[^"]*")*)\s*-->\s*',
  );
  static final _closingHashes = RegExp(r'[ \t]+#+[ \t]*$');
  static final _listMarker = RegExp(r'^ {0,3}([-*+]|\d{1,9}[.)])(\s|$)');
  static final _quote = RegExp(r'^ {0,3}>');

  static bool _blank(String l) => l.trim().isEmpty;

  static bool _isHeadingLine(String l) {
    if (_atx.hasMatch(l)) return true;
    final div = _headingDiv.firstMatch(l);
    return div != null && int.parse(div.group(1)!) >= 7;
  }

  static int _indent(String l) {
    var n = 0;
    for (final c in l.codeUnits) {
      if (c == 0x20) {
        n++;
      } else if (c == 0x09) {
        n += 4;
      } else {
        break;
      }
    }
    return n;
  }

  /// The blocks' line ranges: paragraphs between blank lines (fences whole,
  /// a heading alone, a loose list and its indented continuations together),
  /// with the kind already known for display math.
  static List<(int, int, MdBlockKind?)> _chunks(List<String> lines) {
    final out = <(int, int, MdBlockKind?)>[];
    var i = 0;
    var previousIsList = false;
    while (i < lines.length) {
      if (_blank(lines[i])) {
        i++;
        continue;
      }
      final start = i;
      final first = lines[i];
      MdBlockKind? kind;
      final fence = _fence.firstMatch(first);
      if (fence != null) {
        final mark = fence.group(1)!;
        i++;
        while (i < lines.length) {
          final close = lines[i].trimLeft();
          if (close.startsWith(mark[0] * mark.length) &&
              close.replaceAll(mark[0], '').trim().isEmpty &&
              _indent(lines[i]) <= 3) {
            break;
          }
          i++;
        }
        if (i >= lines.length) i = lines.length - 1;
      } else if (first.trim().startsWith(r'$$')) {
        kind = MdBlockKind.math;
        final t = first.trim();
        if (!(t.length > 4 && t.endsWith(r'$$'))) {
          i++;
          while (i < lines.length && !lines[i].trim().endsWith(r'$$')) {
            i++;
          }
          if (i >= lines.length) i = lines.length - 1;
        }
      } else if (_isHeadingLine(first)) {
        // A heading is a block of its own.
      } else {
        while (i + 1 < lines.length &&
            !_blank(lines[i + 1]) &&
            !_isHeadingLine(lines[i + 1]) &&
            !_fence.hasMatch(lines[i + 1])) {
          i++;
        }
      }
      final end = i;
      i++;
      final isList = _listMarker.hasMatch(first);
      final continues =
          out.isNotEmpty &&
          previousIsList &&
          kind == null &&
          (isList || _indent(first) >= 2) &&
          !_quote.hasMatch(first);
      if (continues) {
        final (s, _, k) = out.removeLast();
        out.add((s, end, k));
      } else {
        out.add((start, end, kind));
        previousIsList = isList;
      }
    }
    return out;
  }

  static MdBlockKind _classify(
    List<String> lines,
    int start,
    int end,
    List<SpecReviewAnnotation> annotations,
  ) {
    if (!_quote.hasMatch(lines[start])) return MdBlockKind.markdown;
    var question = false;
    for (final a in annotations) {
      if (a.line < start || a.line > end) continue;
      switch (a.kind) {
        case SpecReviewAnnotationKind.conflict when a.line == start:
          return MdBlockKind.conflict;
        case SpecReviewAnnotationKind.comment when a.line == start:
          return MdBlockKind.comment;
        case SpecReviewAnnotationKind.question:
          question = true;
        default:
          break;
      }
    }
    return question ? MdBlockKind.question : MdBlockKind.markdown;
  }

  /// The heading the block [start]–[end] is, or null: an ATX heading (any
  /// number of `#`), a SOM heading div of level 7 and deeper, or a setext
  /// heading. [stack] holds the open headings' levels and ids (for the full
  /// ids), [slugs] the anchors used.
  static MdBrowserHeading? _heading(
    List<String> lines,
    int start,
    int end,
    Map<String, int> slugs,
    List<(int, String)> stack,
    Map<String, md.LinkReference> references,
  ) {
    final first = lines[start];
    int? level;
    String? rest;
    var setext = false;
    final atx = _atx.firstMatch(first);
    final div = _headingDiv.firstMatch(first);
    if (start == end && atx != null) {
      level = atx.group(1)!.length;
      rest = (atx.group(2) ?? '').replaceFirst(_closingHashes, '').trim();
    } else if (start == end && div != null && int.parse(div.group(1)!) >= 7) {
      level = int.parse(div.group(1)!);
      rest = div.group(2)!.trim();
    } else if (end > start &&
        RegExp(r'^ {0,3}(=+|-+)\s*$').hasMatch(lines[end]) &&
        !_quote.hasMatch(first) &&
        !_listMarker.hasMatch(first)) {
      level = lines[end].trim().startsWith('=') ? 1 : 2;
      rest = lines.sublist(start, end).join(' ').trim();
      setext = true;
    }
    if (level == null || rest == null) return null;
    String? id;
    final idm = _idComment.firstMatch(rest);
    if (idm != null) {
      id = idm.group(1)!.trim();
      rest = rest.substring(idm.end);
    }
    while (stack.isNotEmpty && stack.last.$1 >= level) {
      stack.removeLast();
    }
    stack.add((level, id ?? ''));
    final fullId = id == null
        ? ''
        : stack.map((s) => s.$2).where((s) => s.isNotEmpty).join('.');
    final nodes = parser(references).parseInline(rest);
    final text = nodes
        .map(mdPlainText)
        .join()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    var anchor = mdAnchorId(text);
    final seen = slugs[anchor];
    slugs[anchor] = (seen ?? -1) + 1;
    if (seen != null) anchor = '$anchor-${seen + 1}';
    return MdBrowserHeading(
      line: start,
      level: level,
      text: text,
      anchor: anchor,
      id: id,
      fullId: fullId,
      source: rest,
      setext: setext,
    );
  }

  static final _rowId = RegExp('^$_sectionId\$');
  static const _formHeaders = {
    'TomSpecField|Value',
    'Section|TomSpecField|Value',
  };

  /// Each row of a records table (first column `Id`) and of a section table
  /// is anchored at the id its first cell starts with, its full id the
  /// heading's above it and its own.
  static void _rowAnchors(
    List<String> lines,
    List<MdBrowserHeading> headings,
    Map<String, int> anchors,
    List<(String, int)> fullIds,
  ) {
    var anchored = false;
    var h = -1;
    for (var i = 0; i < lines.length; i++) {
      while (h + 1 < headings.length && headings[h + 1].line <= i) {
        h++;
      }
      final l = lines[i].trim();
      if (!l.startsWith('|')) {
        anchored = false;
        continue;
      }
      final cells = l
          .substring(1, l.endsWith('|') ? l.length - 1 : l.length)
          .split('|')
          .map((c) => c.trim())
          .toList();
      final header = cells.join('|');
      if (cells.first == 'Id' || header == 'Section|TomSpecField|Value') {
        anchored = true;
        continue;
      }
      if (_formHeaders.contains(header)) {
        anchored = false;
        continue;
      }
      if (!anchored || RegExp(r'^:?-+:?$').hasMatch(cells.first)) continue;
      final plain = cells.first.replaceAll(RegExp(r'<[^>]*>'), '').trim();
      final first = plain.split(RegExp(r'\s+')).first;
      if (!_rowId.hasMatch(first) || !first.contains('-')) continue;
      final parent = h >= 0 ? headings[h].fullId : '';
      final full = parent.isEmpty ? first : '$parent.$first';
      if (anchors.containsKey(first.toLowerCase()) &&
          fullIds.any((f) => f.$1 == full)) {
        continue;
      }
      anchors.putIfAbsent(first.toLowerCase(), () => i);
      fullIds.add((full, i));
    }
  }
}

/// A heading's anchor id, GitHub's way: `Hello World!` → `hello-world`.
String mdAnchorId(String text) => text
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\p{M}\s_-]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), '-')
    .replaceAll(RegExp(r'-+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');
