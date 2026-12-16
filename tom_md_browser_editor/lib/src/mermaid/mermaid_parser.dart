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
      'classDiagram' || 'classDiagram-v2' => _parseClass(lines, first),
      'erDiagram' => _parseEr(lines, first),
      'gantt' => _parseGantt(lines, first),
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
// State diagrams, drawn as flowcharts: a composite state is a group of its
// states, entered at its start and left at its end; a note is a box joined
// to its state by a dotted line.
// ---------------------------------------------------------------------------

final _transition = RegExp(r'^(\S+)\s*-->\s*(\S+)\s*(?::\s*(.*))?$');
final _stateAs = RegExp(r'^state\s+"([^"]*)"\s+as\s+([^\s{]+)\s*(\{)?$');
final _stateNamed = RegExp(r'^state\s+([^\s{"]+)\s*(<<(\w+)>>)?\s*(\{)?$');
final _stateDesc = RegExp(r'^([^\s:]+)\s*:\s*(.+)$');
final _stateNote = RegExp(
  r'^note\s+(left of|right of)\s+(\S+)\s*(?::\s*(.*))?$',
  caseSensitive: false,
);

MermaidDiagram _parseState(List<String> lines, int first) {
  final chart = MermaidFlowchart(MermaidDirection.topDown);
  var starts = 0, ends = 0, notes = 0;
  final groups = <MermaidSubgraph>[];
  // Per composite state: its group, its start and end dots.
  final composites = <String, MermaidSubgraph>{};
  final entries = <String, String>{}, exits = <String, String>{};

  void enter(String id) {
    if (groups.isNotEmpty && !groups.last.nodes.contains(id)) {
      groups.last.nodes.add(id);
    }
  }

  MermaidNode state(String id, {required bool from}) {
    if (id == '[*]') {
      final pid = from ? '[*]start${starts++}' : '[*]end${ends++}';
      enter(pid);
      // The dots of a composite state are where its transitions enter and
      // leave it.
      if (groups.isNotEmpty) {
        final group = groups.last.id;
        if (from) {
          entries.putIfAbsent(group, () => pid);
        } else {
          exits.putIfAbsent(group, () => pid);
        }
      }
      return chart.nodes[pid] = MermaidNode(
        pid,
        label: '',
        shape: MermaidNodeShape.point,
      );
    }
    final node = chart.nodes.putIfAbsent(
      id,
      () => MermaidNode(id, shape: MermaidNodeShape.rounded),
    );
    if (!composites.containsKey(id)) enter(id);
    return node;
  }

  void composite(String id, String title) {
    final group = MermaidSubgraph(id, title);
    chart.subgraphs.add(group);
    composites[id] = group;
    chart.nodes.remove(id);
    for (final g in chart.subgraphs) {
      g.nodes.remove(id);
    }
    groups.add(group);
  }

  void note(String state, String text) {
    final id = 'note${notes++}';
    chart.nodes[id] = MermaidNode(
      id,
      label: _label(text),
      shape: MermaidNodeShape.note,
    );
    enter(id);
    chart.edges.add(
      MermaidEdge(
        id,
        state,
        style: MermaidLineStyle.dotted,
        end: MermaidEdgeEnd.none,
      ),
    );
  }

  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    if (s.startsWith('direction') || s == '--' || s.startsWith('classDef')) {
      continue;
    }
    if (s == '}') {
      if (groups.isNotEmpty) groups.removeLast();
      continue;
    }
    final n = _stateNote.firstMatch(s);
    if (n != null) {
      final target = n.group(2)!;
      var text = n.group(3);
      if (text == null) {
        // A note of several lines, to `end note`.
        final body = <String>[];
        while (++i < lines.length && lines[i].trim() != 'end note') {
          body.add(lines[i].trim());
        }
        text = body.join('\n');
      }
      state(target, from: false);
      note(target, text);
      continue;
    }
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
      if (as.group(3) != null) {
        composite(as.group(2)!, as.group(1)!);
      } else {
        state(as.group(2)!, from: false).label = as.group(1)!;
      }
      continue;
    }
    final named = _stateNamed.firstMatch(s);
    if (named != null) {
      final id = named.group(1)!;
      if (named.group(4) != null) {
        composite(id, id);
        continue;
      }
      final node = state(id, from: false);
      switch (named.group(3)) {
        case 'choice':
          node
            ..shape = MermaidNodeShape.diamond
            ..label = '';
        case 'fork' || 'join':
          node
            ..shape = MermaidNodeShape.point
            ..label = '';
      }
      continue;
    }
    final desc = _stateDesc.firstMatch(s);
    if (desc != null) {
      state(desc.group(1)!, from: false).label =
          '${desc.group(1)}\n${desc.group(2)}';
      continue;
    }
    throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
  }
  // A transition to or from a composite state enters it at its start and
  // leaves it at its end (else its first or last state).
  if (composites.isNotEmpty) {
    String into(String id) {
      final g = composites[id];
      if (g == null) return id;
      return entries[id] ?? (g.nodes.isEmpty ? id : g.nodes.first);
    }

    String outOf(String id) {
      final g = composites[id];
      if (g == null) return id;
      return exits[id] ?? (g.nodes.isEmpty ? id : g.nodes.last);
    }

    final edges = [
      for (final e in chart.edges)
        MermaidEdge(
          outOf(e.from),
          into(e.to),
          label: e.label,
          style: e.style,
          end: e.end,
          start: e.start,
        ),
    ];
    // A composite state with states inside is its group, not a box of its
    // own (a transition named it before or after its block).
    for (final MapEntry(key: id, value: g) in composites.entries) {
      if (g.nodes.isNotEmpty) chart.nodes.remove(id);
    }
    chart.edges
      ..clear()
      ..addAll(
        edges.where(
          (e) =>
              chart.nodes.containsKey(e.from) && chart.nodes.containsKey(e.to),
        ),
      );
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

// ---------------------------------------------------------------------------
// Class diagrams.
// ---------------------------------------------------------------------------

final _className = RegExp(r'^class\s+([^\s{\[]+)(?:\["[^"]*"\])?\s*(\{)?\s*$');
final _classAnnotation = RegExp(r'^<<\s*([^>]+?)\s*>>\s*(\S+)?$');
final _classMember = RegExp(r'^([^\s:]+)\s*:\s*(.+)$');
final _classRelation = RegExp(
  r'^([^\s"]+)\s*(?:"([^"]*)")?\s*(<\||\*|o|<)?(--|\.\.)(\|>|\*|o|>)?\s*'
  r'(?:"([^"]*)")?\s*([^\s"]+)\s*(?::\s*(.*))?$',
);

/// A class name as shown: generics `~T~` as `<T>`.
String _className0(String raw) =>
    raw.replaceAllMapped(RegExp(r'~([^~]*)~'), (m) => '<${m.group(1)}>');

MermaidDiagram _parseClass(List<String> lines, int first) {
  final d = MermaidClassDiagram();
  MermaidClass cls(String id) {
    final name = _className0(id);
    return d.classes.putIfAbsent(name, () => MermaidClass(name));
  }

  void member(MermaidClass c, String m) {
    final t = m.trim();
    if (t.isEmpty) return;
    final shown = _className0(t);
    (t.contains('(') ? c.methods : c.attributes).add(shown);
  }

  var namespaces = 0;
  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    final word = s.split(RegExp(r'\s+')).first;
    if (word == 'direction') {
      d.direction = _FlowParser._direction(s.substring(9).trim());
      continue;
    }
    if (const {
      'note',
      'classDef',
      'style',
      'cssClass',
      'click',
      'callback',
      'link',
    }.contains(word)) {
      continue;
    }
    if (word == 'namespace') {
      namespaces++;
      continue;
    }
    if (s == '}') {
      if (namespaces > 0) namespaces--;
      continue;
    }
    final named = _className.firstMatch(s);
    if (named != null) {
      final c = cls(named.group(1)!);
      if (named.group(2) != null) {
        // The class's block, to its `}`.
        while (++i < lines.length && lines[i].trim() != '}') {
          final m = lines[i].trim();
          if (m.isEmpty || m.startsWith('%%')) continue;
          final a = _classAnnotation.firstMatch(m);
          if (a != null && a.group(2) == null) {
            c.annotation = a.group(1);
          } else {
            member(c, m);
          }
        }
      }
      continue;
    }
    final a = _classAnnotation.firstMatch(s);
    if (a != null && a.group(2) != null) {
      cls(a.group(2)!).annotation = a.group(1);
      continue;
    }
    final r = _classRelation.firstMatch(s);
    if (r != null) {
      final left = r.group(3), right = r.group(5);
      final dashed = r.group(4) == '..';
      final marker = left ?? right;
      final kind = switch (marker) {
        '<|' || '|>' =>
          dashed
              ? MermaidRelationKind.realization
              : MermaidRelationKind.inheritance,
        '*' => MermaidRelationKind.composition,
        'o' => MermaidRelationKind.aggregation,
        '<' || '>' =>
          dashed
              ? MermaidRelationKind.dependency
              : MermaidRelationKind.association,
        _ => dashed ? MermaidRelationKind.dashedLink : MermaidRelationKind.link,
      };
      final from = cls(r.group(1)!).name, to = cls(r.group(7)!).name;
      d.relations.add(
        MermaidRelation(
          from,
          to,
          kind,
          atFrom: left != null,
          fromCardinality: r.group(2),
          toCardinality: r.group(6),
          label: r.group(8) == null ? null : _label(r.group(8)!),
        ),
      );
      continue;
    }
    final m = _classMember.firstMatch(s);
    if (m != null) {
      member(cls(m.group(1)!), m.group(2)!);
      continue;
    }
    throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
  }
  return d;
}

// ---------------------------------------------------------------------------
// Entity-relationship diagrams.
// ---------------------------------------------------------------------------

final _erRelationship = RegExp(
  r'^([^\s{]+)\s*(\|o|\|\||\}o|\}\|)(--|\.\.)(o\||\|\||o\{|\|\{)\s*'
  r'([^\s:]+)\s*:\s*(.+)$',
);
final _erEntity = RegExp(r'^([^\s{]+)\s*(\{)?$');
final _erAttribute = RegExp(
  r'^(\S+)\s+(\S+)((?:\s+(?:PK|FK|UK)\s*,?)*)\s*(?:"([^"]*)")?$',
);

MermaidCardinality _cardinality(String marks) => switch (marks) {
  '|o' || 'o|' => MermaidCardinality.zeroOrOne,
  '||' => MermaidCardinality.exactlyOne,
  '}o' || 'o{' => MermaidCardinality.zeroOrMore,
  _ => MermaidCardinality.oneOrMore,
};

MermaidDiagram _parseEr(List<String> lines, int first) {
  final d = MermaidErDiagram();
  MermaidEntity entity(String name) =>
      d.entities.putIfAbsent(name, () => MermaidEntity(name));
  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    final word = s.split(RegExp(r'\s+')).first;
    if (word == 'direction') {
      d.direction = _FlowParser._direction(s.substring(9).trim());
      continue;
    }
    if (word == 'title' || word == 'classDef' || word == 'style') continue;
    final r = _erRelationship.firstMatch(s);
    if (r != null) {
      final from = entity(r.group(1)!).name, to = entity(r.group(5)!).name;
      d.relationships.add(
        MermaidRelationship(
          from,
          to,
          _cardinality(r.group(2)!),
          _cardinality(r.group(4)!),
          _label(r.group(6)!),
          identifying: r.group(3) == '--',
        ),
      );
      continue;
    }
    final e = _erEntity.firstMatch(s);
    if (e != null) {
      final ent = entity(e.group(1)!);
      if (e.group(2) != null) {
        // Its attributes, to the `}`.
        while (++i < lines.length && lines[i].trim() != '}') {
          final a = lines[i].trim();
          if (a.isEmpty || a.startsWith('%%')) continue;
          final m = _erAttribute.firstMatch(a);
          if (m == null) {
            throw _MermaidSyntax(i, MermaidProblem.unreadable, a);
          }
          ent.attributes.add(
            MermaidAttribute(
              m.group(1)!,
              m.group(2)!,
              keys: [
                for (final k in RegExp(r'PK|FK|UK').allMatches(m.group(3)!))
                  k.group(0)!,
              ],
              comment: m.group(4),
            ),
          );
        }
      }
      continue;
    }
    throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
  }
  return d;
}

// ---------------------------------------------------------------------------
// Gantt charts.
// ---------------------------------------------------------------------------

final _duration = RegExp(r'^(\d+(?:\.\d+)?)\s*(ms|s|m|h|d|w|y)$');
const _taskTags = {'done', 'active', 'crit', 'milestone'};

/// A date of a gantt chart: `YYYY-MM-DD`, with a time (`HH:mm`, `HH:mm:ss`)
/// when written; read as UTC, so a day is always 24 hours. Null when it is
/// none.
DateTime? _ganttDate(String s) {
  final m = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?$',
  ).firstMatch(s.trim());
  if (m == null) return null;
  int at(int g) => int.parse(m.group(g) ?? '0');
  return DateTime.utc(at(1), at(2), at(3), at(4), at(5), at(6));
}

/// A duration (`3d`, `2w`, `12h`), or null.
Duration? _ganttDuration(String s) {
  final m = _duration.firstMatch(s.trim());
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  final ms = switch (m.group(2)!) {
    'ms' => n,
    's' => n * 1000,
    'm' => n * 60000,
    'h' => n * 3600000,
    'd' => n * 86400000,
    'w' => n * 7 * 86400000,
    _ => n * 365 * 86400000,
  };
  return Duration(milliseconds: ms.round());
}

MermaidDiagram _parseGantt(List<String> lines, int first) {
  final d = MermaidGantt();
  final byId = <String, MermaidTask>{};
  MermaidTask? last;
  MermaidGanttSection section() {
    if (d.sections.isEmpty) d.sections.add(MermaidGanttSection(''));
    return d.sections.last;
  }

  for (var i = first + 1; i < lines.length; i++) {
    if (_skip(lines[i])) continue;
    final s = lines[i].trim();
    final word = s.split(RegExp(r'\s+')).first;
    switch (word) {
      case 'title':
        d.title = s.substring(5).trim();
        continue;
      case 'section':
        d.sections.add(MermaidGanttSection(s.substring(7).trim()));
        continue;
      case 'dateFormat' ||
          'axisFormat' ||
          'tickInterval' ||
          'excludes' ||
          'includes' ||
          'todayMarker' ||
          'weekday' ||
          'inclusiveEndDates' ||
          'topAxis' ||
          'displayMode' ||
          'click':
        continue;
    }
    final colon = s.indexOf(':');
    if (colon <= 0) throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
    final name = s.substring(0, colon).trim();
    final items = s
        .substring(colon + 1)
        .split(',')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    final tags = <String>{};
    while (items.isNotEmpty && _taskTags.contains(items.first)) {
      tags.add(items.removeAt(0));
    }
    String? id;
    if (items.length == 3) id = items.removeAt(0);
    DateTime? start;
    String endText;
    if (items.length == 2) {
      final from = items[0];
      if (from.startsWith('after ')) {
        DateTime? latest;
        for (final ref in from.substring(6).trim().split(RegExp(r'\s+'))) {
          final t = byId[ref];
          if (t != null && (latest == null || t.end.isAfter(latest))) {
            latest = t.end;
          }
        }
        start = latest;
      } else {
        start = _ganttDate(from);
      }
      endText = items[1];
    } else if (items.length == 1) {
      // One item: an id-less duration or end after the task before.
      start = last?.end;
      endText = items[0];
    } else {
      throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
    }
    if (start == null) throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
    final milestone = tags.contains('milestone');
    final duration = _ganttDuration(endText);
    final end = milestone
        ? start
        : duration != null
        ? start.add(duration)
        : _ganttDate(endText);
    if (end == null) throw _MermaidSyntax(i, MermaidProblem.unreadable, s);
    final task = MermaidTask(
      name,
      start,
      end,
      id: id,
      done: tags.contains('done'),
      active: tags.contains('active'),
      critical: tags.contains('crit'),
      milestone: milestone,
    );
    if (id != null) byId[id] = task;
    section().tasks.add(task);
    last = task;
  }
  return d;
}
