// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'mermaid_model.dart';

/// Reads a mermaid [source] (the text of a ` ```mermaid ` fence).
MermaidDiagram parseMermaid(String source) {
  final lines = source.split('\n');
  var first = 0;
  while (first < lines.length && _skip(lines[first])) {
    first++;
  }
  if (first == lines.length) {
    return const MermaidInvalid(0, MermaidProblem.empty);
  }
  final header = lines[first].trim();
  final type = header.split(RegExp(r'\s+')).first;
  try {
    return switch (type) {
      'graph' || 'flowchart' => _FlowParser(lines, first).parse(header),
      'stateDiagram' || 'stateDiagram-v2' => _parseState(lines, first),
      'sequenceDiagram' => _parseSequence(lines, first),
      'pie' => _parsePie(lines, first, header),
      _ => MermaidUnsupported(type),
    };
  } on _MermaidSyntax catch (e) {
    return MermaidInvalid(e.line, e.problem, e.detail);
  }
}

class _MermaidSyntax implements Exception {
  _MermaidSyntax(this.line, this.problem, this.detail);
  final int line;
  final MermaidProblem problem;
  final String detail;
}

bool _skip(String line) {
  final t = line.trim();
  return t.isEmpty || t.startsWith('%%');
}

/// A label as written: quotes removed, `<br>` as a line break.
String _label(String raw) {
  var t = raw.trim();
  if (t.length >= 2 && t.startsWith('"') && t.endsWith('"')) {
    t = t.substring(1, t.length - 1);
  }
  return t.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
}

// ---------------------------------------------------------------------------
// Flowcharts.
// ---------------------------------------------------------------------------

/// The node shapes by their opening bracket, longest first.
const _shapes = <(String, String, MermaidNodeShape)>[
  ('(((', ')))', MermaidNodeShape.circle),
  ('([', '])', MermaidNodeShape.stadium),
  ('[[', ']]', MermaidNodeShape.subroutine),
  ('[(', ')]', MermaidNodeShape.cylinder),
  ('((', '))', MermaidNodeShape.circle),
  ('{{', '}}', MermaidNodeShape.hexagon),
  ('[/', '/]', MermaidNodeShape.parallelogram),
  (r'[\', r'\]', MermaidNodeShape.parallelogram),
  ('[/', r'\]', MermaidNodeShape.trapezoid),
  (r'[\', '/]', MermaidNodeShape.trapezoid),
  ('[', ']', MermaidNodeShape.rectangle),
  ('(', ')', MermaidNodeShape.rounded),
  ('{', '}', MermaidNodeShape.diamond),
  ('>', ']', MermaidNodeShape.flag),
];

final _nodeId = RegExp(r'[A-Za-z0-9_\-.:À-￿]+');

/// A link with its text between pipes, or none: `-->`, `-.->`, `==>`,
/// `---`, `--o`, `--x`, `<-->`, `~~~`.
final _link = RegExp(
  r'(<|o|x)?(-{2,}>|-{2,}o|-{2,}x|-{3,}|-\.+->|-\.+-|={2,}>|={3,}|~{3,})'
  r'(?:\|([^|]*)\|)?',
);

/// A link with its text inside: `-- text -->`, `-. text .->`,
/// `== text ==>`.
final _textLink = RegExp(
  r'(<)?(--|-\.|==)\s+(.+?)\s+(-{2,}>|-{3,}|\.-+>|\.-|={2,}>|={3,})',
);

class _FlowParser {
  _FlowParser(this.lines, this.first);

  final List<String> lines;
  final int first;
  late MermaidFlowchart chart;
  final _groups = <MermaidSubgraph>[];
  var _lineNo = 0;

  MermaidFlowchart parse(String header) {
    final parts = header.split(RegExp(r'\s+'));
    chart = MermaidFlowchart(_direction(parts.length > 1 ? parts[1] : 'TD'));
    for (var i = first + 1; i < lines.length; i++) {
      _lineNo = i;
      if (_skip(lines[i])) continue;
      for (final statement in lines[i].split(';')) {
        if (statement.trim().isNotEmpty) _statement(statement.trim());
      }
    }
    return chart;
  }

  static MermaidDirection _direction(String d) => switch (d.toUpperCase()) {
    'LR' => MermaidDirection.leftRight,
    'RL' => MermaidDirection.rightLeft,
    'BT' => MermaidDirection.bottomUp,
    _ => MermaidDirection.topDown,
  };

  void _statement(String s) {
    final word = s.split(RegExp(r'\s+')).first;
    switch (word) {
      case 'subgraph':
        final rest = s.substring(word.length).trim();
        final m = RegExp(r'^([^\s\[]+)\s*(?:\[(.*)\])?$').firstMatch(rest);
        final id = m?.group(1) ?? 'subgraph${chart.subgraphs.length}';
        final group = MermaidSubgraph(
          id,
          _label(m?.group(2) ?? (m == null ? rest : id)),
        );
        chart.subgraphs.add(group);
        _groups.add(group);
        return;
      case 'end':
        if (_groups.isNotEmpty) _groups.removeLast();
        return;
      case 'direction' ||
          'classDef' ||
          'class' ||
          'style' ||
          'linkStyle' ||
          'click':
        return;
    }
    _chain(s);
  }

  /// `A --> B & C -- text --> D`.
  void _chain(String s) {
    var at = 0;
    (List<String>, int) nodes() {
      final ids = <String>[];
      while (true) {
        final (id, next) = _node(s, at);
        ids.add(id);
        at = _ws(s, next);
        if (at < s.length && s[at] == '&') {
          at = _ws(s, at + 1);
          continue;
        }
        return (ids, at);
      }
    }

    var (left, _) = nodes();
    while (at < s.length) {
      final link = _readLink(s, at);
      if (link == null) {
        throw _MermaidSyntax(
          _lineNo,
          MermaidProblem.unreadable,
          s.substring(at),
        );
      }
      at = _ws(s, link.$2);
      final (right, _) = nodes();
      for (final a in left) {
        for (final b in right) {
          chart.edges.add(link.$1(a, b));
        }
      }
      left = right;
    }
  }

  int _ws(String s, int at) {
    while (at < s.length && (s[at] == ' ' || s[at] == '\t')) {
      at++;
    }
    return at;
  }

  /// A node at [at] (defining it when it has a shape): its id and the end.
  (String, int) _node(String s, int at) {
    final m = _nodeId.matchAsPrefix(s, at);
    if (m == null) {
      throw _MermaidSyntax(_lineNo, MermaidProblem.nodeExpected, s);
    }
    var id = m.group(0)!;
    var end = m.end;
    // An id ending in link characters belongs to the link (`A-->B`).
    final dash = RegExp(r'[-.]+$').firstMatch(id);
    if (dash != null && dash.start > 0) {
      id = id.substring(0, dash.start);
      end = m.start + id.length;
    }
    final node = chart.nodes.putIfAbsent(id, () => MermaidNode(id));
    if (_groups.isNotEmpty && !_groups.last.nodes.contains(id)) {
      _groups.last.nodes.add(id);
    }
    for (final (open, close, shape) in _shapes) {
      if (!s.startsWith(open, end)) continue;
      final from = end + open.length;
      final to = _closing(s, from, close);
      if (to < 0) continue;
      node
        ..label = _label(s.substring(from, to))
        ..shape = shape;
      return (id, to + close.length);
    }
    return (id, end);
  }

  /// Where [close] ends a node's text from [from], quotes skipped; -1.
  int _closing(String s, int from, String close) {
    var quoted = false;
    for (var i = from; i < s.length; i++) {
      if (s[i] == '"') quoted = !quoted;
      if (!quoted && s.startsWith(close, i)) return i;
    }
    return -1;
  }

  /// The link at [at]: how it makes an edge, and where it ends.
  (MermaidEdge Function(String, String), int)? _readLink(String s, int at) {
    final t = _textLink.matchAsPrefix(s, at);
    if (t != null) {
      final both = t.group(1) != null;
      final style = _style(t.group(2)! + t.group(4)!);
      final arrow = t.group(4)!.endsWith('>');
      return (
        (a, b) => MermaidEdge(
          a,
          b,
          label: _label(t.group(3)!),
          style: style,
          end: arrow ? MermaidEdgeEnd.arrow : MermaidEdgeEnd.none,
          start: both ? MermaidEdgeEnd.arrow : MermaidEdgeEnd.none,
        ),
        t.end,
      );
    }
    final m = _link.matchAsPrefix(s, at);
    if (m == null) return null;
    final body = m.group(2)!;
    final head = m.group(1);
    final end = body.endsWith('>')
        ? MermaidEdgeEnd.arrow
        : body.endsWith('o') && !body.startsWith('o')
        ? MermaidEdgeEnd.circle
        : body.endsWith('x')
        ? MermaidEdgeEnd.cross
        : MermaidEdgeEnd.none;
    final start = switch (head) {
      '<' => MermaidEdgeEnd.arrow,
      'o' => MermaidEdgeEnd.circle,
      'x' => MermaidEdgeEnd.cross,
      _ => MermaidEdgeEnd.none,
    };
    final label = m.group(3);
    return (
      (a, b) => MermaidEdge(
        a,
        b,
        label: label == null ? null : _label(label),
        style: _style(body),
        end: end,
        start: start,
      ),
      m.end,
    );
  }

  static MermaidLineStyle _style(String body) => body.contains('~')
      ? MermaidLineStyle.invisible
      : body.contains('.')
      ? MermaidLineStyle.dotted
      : body.contains('=')
      ? MermaidLineStyle.thick
      : MermaidLineStyle.solid;
}

// ---------------------------------------------------------------------------
// State diagrams, drawn as flowcharts.
// ---------------------------------------------------------------------------

final _transition = RegExp(r'^(\S+)\s*-->\s*(\S+)\s*(?::\s*(.*))?$');
final _stateAs = RegExp(r'^state\s+"([^"]*)"\s+as\s+(\S+)');
final _stateDesc = RegExp(r'^([^\s:]+)\s*:\s*(.+)$');

MermaidDiagram _parseState(List<String> lines, int first) {
  final chart = MermaidFlowchart(MermaidDirection.topDown);
  var starts = 0, ends = 0;
  MermaidNode state(String id, {required bool from}) {
    if (id == '[*]') {
      final pid = from ? '[*]start${starts++}' : '[*]end${ends++}';
      return chart.nodes[pid] = MermaidNode(
        pid,
        label: '',
        shape: MermaidNodeShape.point,
      );
    }
    return chart.nodes.putIfAbsent(
      id,
      () => MermaidNode(id, shape: MermaidNodeShape.rounded),
    );
  }

  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    if (s.startsWith('direction')) continue;
    if (s == '}' || s.startsWith('note') || s.startsWith('end note')) continue;
    final t = _transition.firstMatch(s);
    if (t != null) {
      final a = state(t.group(1)!, from: true);
      final b = state(t.group(2)!, from: false);
      final label = t.group(3);
      chart.edges.add(
        MermaidEdge(a.id, b.id, label: label == null ? null : _label(label)),
      );
      continue;
    }
    final as = _stateAs.firstMatch(s);
    if (as != null) {
      state(as.group(2)!, from: false).label = as.group(1)!;
      continue;
    }
    final desc = _stateDesc.firstMatch(s);
    if (desc != null) {
      state(desc.group(1)!, from: false).label =
          '${desc.group(1)}\n${desc.group(2)}';
      continue;
    }
    if (s.startsWith('state ')) {
      state(s.substring(6).replaceAll('{', '').trim(), from: false);
    }
  }
  return chart;
}

// ---------------------------------------------------------------------------
// Sequence diagrams.
// ---------------------------------------------------------------------------

final _participant = RegExp(r'^(participant|actor)\s+(\S+?)(?:\s+as\s+(.+))?$');
final _message = RegExp(
  r'^(.+?)\s*(-->>|->>|-->|->|--x|-x|--\)|-\))\s*([+-]?)(.+?)\s*:\s*(.*)$',
);
final _note = RegExp(
  r'^note\s+(left of|right of|over)\s+([^:]+):\s*(.*)$',
  caseSensitive: false,
);
const _frameStarts = {'loop', 'alt', 'opt', 'par', 'critical', 'break', 'rect'};
const _frameDividers = {'else', 'and', 'option'};

MermaidDiagram _parseSequence(List<String> lines, int first) {
  final d = MermaidSequenceDiagram();
  var numbered = false;
  var number = 0;
  void meet(String id) =>
      d.participants.putIfAbsent(id, () => MermaidParticipant(id));
  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    final word = s.split(RegExp(r'\s+')).first;
    if (word == 'autonumber') {
      numbered = true;
      continue;
    }
    if (word == 'activate' || word == 'deactivate' || word == 'title') {
      continue;
    }
    if (word == 'end') {
      d.rows.add(const MermaidFrameEnd());
      continue;
    }
    if (_frameStarts.contains(word) || _frameDividers.contains(word)) {
      d.rows.add(
        MermaidFrameStart(
          word,
          s.substring(word.length).trim(),
          divider: _frameDividers.contains(word),
        ),
      );
      continue;
    }
    final p = _participant.firstMatch(s);
    if (p != null) {
      final id = p.group(2)!;
      d.participants[id] = MermaidParticipant(
        id,
        label: p.group(3) == null ? null : _label(p.group(3)!),
        actor: p.group(1) == 'actor',
      );
      continue;
    }
    final n = _note.firstMatch(s);
    if (n != null) {
      final who = n.group(2)!.split(',').map((x) => x.trim()).toList();
      who.forEach(meet);
      d.rows.add(
        MermaidNote(who, n.group(1)!.toLowerCase(), _label(n.group(3)!)),
      );
      continue;
    }
    final m = _message.firstMatch(s);
    if (m != null) {
      final from = m.group(1)!.trim(), to = m.group(4)!.trim();
      meet(from);
      meet(to);
      final arrow = m.group(2)!;
      d.rows.add(
        MermaidMessage(
          from,
          to,
          _label(m.group(5)!),
          dotted: arrow.startsWith('--'),
          end: arrow.endsWith('x')
              ? MermaidEdgeEnd.cross
              : arrow.endsWith('>') || arrow.endsWith(')')
              ? MermaidEdgeEnd.arrow
              : MermaidEdgeEnd.none,
          number: numbered ? ++number : null,
        ),
      );
      continue;
    }
    throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
  }
  return d;
}

// ---------------------------------------------------------------------------
// Pie charts.
// ---------------------------------------------------------------------------

final _slice = RegExp(r'^"([^"]*)"\s*:\s*([0-9]+(?:\.[0-9]+)?)$');

MermaidDiagram _parsePie(List<String> lines, int first, String header) {
  String? title;
  final inHeader = RegExp(r'title\s+(.*)$').firstMatch(header);
  if (inHeader != null) title = inHeader.group(1)!.trim();
  final rows = <(String, double)>[];
  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    if (s.startsWith('title ')) {
      title = s.substring(6).trim();
      continue;
    }
    if (s == 'showData') continue;
    final m = _slice.firstMatch(s);
    if (m == null) throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
    rows.add((m.group(1)!, double.parse(m.group(2)!)));
  }
  return MermaidPieChart(title)..slices.addAll(rows);
}
