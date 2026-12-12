// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The diagrams of a ` ```mermaid ` fence this package draws itself, in Dart:
/// flowcharts (`graph`, `flowchart`), state diagrams (`stateDiagram`, drawn
/// as flowcharts), sequence diagrams and pie charts. Every other diagram type
/// is [MermaidUnsupported]: the view shows its source.
library;

/// A parsed diagram.
sealed class MermaidDiagram {
  const MermaidDiagram();
}

/// A diagram type this package does not draw (its source is shown).
final class MermaidUnsupported extends MermaidDiagram {
  /// The type named on the first line, e.g. `gantt`.
  const MermaidUnsupported(this.type);

  /// The type named on the first line.
  final String type;
}

/// What is wrong with a source this package could not read.
enum MermaidProblem {
  /// Nothing but blank lines and comments.
  empty,

  /// A node was expected ([MermaidInvalid.detail]: the statement).
  nodeExpected,

  /// A line or a part of it is not understood ([MermaidInvalid.detail]).
  unreadable,
}

/// A source this package could not read.
final class MermaidInvalid extends MermaidDiagram {
  /// The source's [line] (0-based) has [problem]; [detail] the text at fault.
  const MermaidInvalid(this.line, this.problem, [this.detail = '']);

  /// The line of the source (0-based).
  final int line;

  /// What is wrong.
  final MermaidProblem problem;

  /// The text at fault.
  final String detail;
}

/// The direction a flowchart's ranks run in.
enum MermaidDirection {
  /// Top to bottom (`TD`, `TB`).
  topDown,

  /// Bottom to top (`BT`).
  bottomUp,

  /// Left to right (`LR`).
  leftRight,

  /// Right to left (`RL`).
  rightLeft;

  /// Whether ranks are laid out along the horizontal axis.
  bool get horizontal => this == leftRight || this == rightLeft;
}

/// The outline of a flowchart node.
enum MermaidNodeShape {
  /// `[text]`.
  rectangle,

  /// `(text)`.
  rounded,

  /// `([text])`.
  stadium,

  /// `[[text]]`.
  subroutine,

  /// `[(text)]`.
  cylinder,

  /// `((text))`, `(((text)))`.
  circle,

  /// `>text]`.
  flag,

  /// `{text}`.
  diamond,

  /// `{{text}}`.
  hexagon,

  /// `[/text/]`, `[\text\]`.
  parallelogram,

  /// `[/text\]`, `[\text/]`.
  trapezoid,

  /// A state diagram's start and end (`[*]`): a filled dot.
  point,
}

/// A flowchart node.
class MermaidNode {
  /// The node [id] with its [label] and [shape].
  MermaidNode(this.id, {String? label, this.shape = MermaidNodeShape.rectangle})
    : label = label ?? id;

  /// The id the source names it by.
  final String id;

  /// The text shown.
  String label;

  /// The outline.
  MermaidNodeShape shape;
}

/// How an edge's line is drawn.
enum MermaidLineStyle {
  /// `-->`, `---`.
  solid,

  /// `-.->`, `-.-`.
  dotted,

  /// `==>`, `===`.
  thick,

  /// `~~~`: laid out, not drawn.
  invisible,
}

/// What an edge's end shows.
enum MermaidEdgeEnd {
  /// Nothing.
  none,

  /// An arrowhead.
  arrow,

  /// A small circle (`--o`).
  circle,

  /// A cross (`--x`).
  cross,
}

/// A flowchart edge.
class MermaidEdge {
  /// An edge [from] → [to].
  const MermaidEdge(
    this.from,
    this.to, {
    this.label,
    this.style = MermaidLineStyle.solid,
    this.end = MermaidEdgeEnd.arrow,
    this.start = MermaidEdgeEnd.none,
  });

  /// The node the edge leaves.
  final String from;

  /// The node it reaches.
  final String to;

  /// The text on it.
  final String? label;

  /// How the line is drawn.
  final MermaidLineStyle style;

  /// What its end at [to] shows.
  final MermaidEdgeEnd end;

  /// What its end at [from] shows (`<-->`).
  final MermaidEdgeEnd start;
}

/// A `subgraph … end` group.
class MermaidSubgraph {
  /// The group [id] with its [title].
  MermaidSubgraph(this.id, this.title);

  /// The id.
  final String id;

  /// The title shown.
  final String title;

  /// The nodes inside, in order.
  final nodes = <String>[];
}

/// A flowchart (also a state diagram).
final class MermaidFlowchart extends MermaidDiagram {
  /// A flowchart running in [direction].
  MermaidFlowchart(this.direction);

  /// The direction its ranks run in.
  final MermaidDirection direction;

  /// The nodes by id, in the order they were named.
  final nodes = <String, MermaidNode>{};

  /// The edges, in order.
  final edges = <MermaidEdge>[];

  /// The groups.
  final subgraphs = <MermaidSubgraph>[];
}

/// A sequence diagram participant.
class MermaidParticipant {
  /// The participant [id] shown as [label].
  MermaidParticipant(this.id, {String? label, this.actor = false})
    : label = label ?? id;

  /// The id messages name.
  final String id;

  /// The text shown.
  final String label;

  /// Whether it is drawn as an actor (`actor`).
  final bool actor;
}

/// What one row of a sequence diagram is.
sealed class MermaidSequenceRow {
  const MermaidSequenceRow();
}

/// A message between two participants (the same one: a self message).
final class MermaidMessage extends MermaidSequenceRow {
  /// A message [from] → [to] saying [text].
  const MermaidMessage(
    this.from,
    this.to,
    this.text, {
    this.dotted = false,
    this.end = MermaidEdgeEnd.arrow,
    this.number,
  });

  /// The sender.
  final String from;

  /// The receiver.
  final String to;

  /// The text above the arrow.
  final String text;

  /// Whether the line is dotted (a reply).
  final bool dotted;

  /// The arrow's end.
  final MermaidEdgeEnd end;

  /// The number `autonumber` gives it, or null.
  final int? number;
}

/// A note beside or over participants.
final class MermaidNote extends MermaidSequenceRow {
  /// A note at [participants] ([placement] `left of`, `right of`, `over`).
  const MermaidNote(this.participants, this.placement, this.text);

  /// The participants it is at (one, or two for `over A,B`).
  final List<String> participants;

  /// `left of`, `right of` or `over`.
  final String placement;

  /// The text.
  final String text;
}

/// The start of a frame (`loop`, `alt`, `opt`, `par`, `critical`, `break`,
/// `rect`), or a divider inside one (`else`, `and`, `option`).
final class MermaidFrameStart extends MermaidSequenceRow {
  /// A frame of [kind] titled [title]; [divider] for `else` and the like.
  const MermaidFrameStart(this.kind, this.title, {this.divider = false});

  /// The keyword.
  final String kind;

  /// The title after it.
  final String title;

  /// Whether it divides a frame rather than starting one.
  final bool divider;
}

/// The end of a frame.
final class MermaidFrameEnd extends MermaidSequenceRow {
  /// The `end` line.
  const MermaidFrameEnd();
}

/// A sequence diagram.
final class MermaidSequenceDiagram extends MermaidDiagram {
  /// An empty diagram.
  MermaidSequenceDiagram();

  /// The participants, in order.
  final participants = <String, MermaidParticipant>{};

  /// The rows, top to bottom.
  final rows = <MermaidSequenceRow>[];
}

/// A pie chart.
final class MermaidPieChart extends MermaidDiagram {
  /// A chart titled [title].
  MermaidPieChart(this.title);

  /// The title, or null.
  final String? title;

  /// The slices: label and value, in order.
  final slices = <(String, double)>[];
}
