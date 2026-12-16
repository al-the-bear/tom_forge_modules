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

  /// A state diagram's note: a box in the notes' colour, joined to its
  /// state by a dotted line.
  note,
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

// ---------------------------------------------------------------------------
// Class diagrams.
// ---------------------------------------------------------------------------

/// A class of a class diagram: its name, annotation (`<<interface>>`) and
/// members, attributes and methods as written.
class MermaidClass {
  /// The class [name].
  MermaidClass(this.name);

  /// Its name (generics written `List~int~` shown as `List<int>`).
  final String name;

  /// Its annotation without the brackets (`interface`), or null.
  String? annotation;

  /// Its attributes, as written (`+String name`).
  final attributes = <String>[];

  /// Its methods, as written (`+getName() String`).
  final methods = <String>[];
}

/// What a class relation is.
enum MermaidRelationKind {
  /// `<|--`: inheritance, a hollow triangle at the parent.
  inheritance,

  /// `*--`: composition, a filled diamond at the whole.
  composition,

  /// `o--`: aggregation, a hollow diamond at the whole.
  aggregation,

  /// `<--`, `-->`: association, an open arrow.
  association,

  /// `--`: a plain link.
  link,

  /// `<..`, `..>`: dependency, a dashed open arrow.
  dependency,

  /// `<|..`, `..|>`: realization, a dashed line and a hollow triangle.
  realization,

  /// `..`: a dashed link.
  dashedLink,
}

/// A relation of a class diagram, as written: [from] is the class on the
/// left, [to] the one on the right; the marker is drawn at the end the
/// arrow written points to ([atFrom]).
class MermaidRelation {
  /// A relation of [kind] between [from] and [to].
  const MermaidRelation(
    this.from,
    this.to,
    this.kind, {
    this.atFrom = false,
    this.fromCardinality,
    this.toCardinality,
    this.label,
  });

  /// The class on the left.
  final String from;

  /// The class on the right.
  final String to;

  /// What it is.
  final MermaidRelationKind kind;

  /// Whether its marker is at [from] (written on the left, `<|--`).
  final bool atFrom;

  /// The cardinality at [from] (`"1"`), or null.
  final String? fromCardinality;

  /// The cardinality at [to] (`"*"`), or null.
  final String? toCardinality;

  /// The relation's label, or null.
  final String? label;

  /// Whether the line is dashed.
  bool get dashed =>
      kind == MermaidRelationKind.dependency ||
      kind == MermaidRelationKind.realization ||
      kind == MermaidRelationKind.dashedLink;
}

/// A class diagram (`classDiagram`).
final class MermaidClassDiagram extends MermaidDiagram {
  /// A class diagram laid out in [direction].
  MermaidClassDiagram([this.direction = MermaidDirection.topDown]);

  /// How it is laid out.
  MermaidDirection direction;

  /// Its classes, in the order named.
  final classes = <String, MermaidClass>{};

  /// Its relations.
  final relations = <MermaidRelation>[];
}

// ---------------------------------------------------------------------------
// Entity-relationship diagrams.
// ---------------------------------------------------------------------------

/// An attribute of an entity: its type, name, keys (`PK`, `FK`, `UK`) and
/// comment.
class MermaidAttribute {
  /// The attribute [name] of [type].
  const MermaidAttribute(
    this.type,
    this.name, {
    this.keys = const [],
    this.comment,
  });

  /// Its type.
  final String type;

  /// Its name.
  final String name;

  /// Its keys.
  final List<String> keys;

  /// Its comment, or null.
  final String? comment;
}

/// An entity of an entity-relationship diagram.
class MermaidEntity {
  /// The entity [name].
  MermaidEntity(this.name);

  /// Its name.
  final String name;

  /// Its attributes, in order.
  final attributes = <MermaidAttribute>[];
}

/// How many of an entity a relationship end takes (crow's foot notation).
enum MermaidCardinality {
  /// `|o`, `o|`: zero or one.
  zeroOrOne,

  /// `||`: exactly one.
  exactlyOne,

  /// `}o`, `o{`: zero or more.
  zeroOrMore,

  /// `}|`, `|{`: one or more.
  oneOrMore,
}

/// A relationship of an entity-relationship diagram.
class MermaidRelationship {
  /// A relationship between [from] and [to], [label]led.
  const MermaidRelationship(
    this.from,
    this.to,
    this.fromCardinality,
    this.toCardinality,
    this.label, {
    this.identifying = true,
  });

  /// The entity on the left.
  final String from;

  /// The entity on the right.
  final String to;

  /// How many of [from] each [to] has.
  final MermaidCardinality fromCardinality;

  /// How many of [to] each [from] has.
  final MermaidCardinality toCardinality;

  /// Its label.
  final String label;

  /// Whether it is identifying (`--`, a solid line) or not (`..`, dashed).
  final bool identifying;
}

/// An entity-relationship diagram (`erDiagram`).
final class MermaidErDiagram extends MermaidDiagram {
  /// An entity-relationship diagram laid out in [direction].
  MermaidErDiagram([this.direction = MermaidDirection.topDown]);

  /// How it is laid out.
  MermaidDirection direction;

  /// Its entities, in the order named.
  final entities = <String, MermaidEntity>{};

  /// Its relationships.
  final relationships = <MermaidRelationship>[];
}

// ---------------------------------------------------------------------------
// Gantt charts.
// ---------------------------------------------------------------------------

/// A task of a gantt chart: its name, its time and what it is.
class MermaidTask {
  /// The task [name] from [start] to [end].
  const MermaidTask(
    this.name,
    this.start,
    this.end, {
    this.id,
    this.done = false,
    this.active = false,
    this.critical = false,
    this.milestone = false,
  });

  /// Its name.
  final String name;

  /// Its id, or null.
  final String? id;

  /// When it starts.
  final DateTime start;

  /// When it ends (a milestone: its start).
  final DateTime end;

  /// `done`.
  final bool done;

  /// `active`.
  final bool active;

  /// `crit`.
  final bool critical;

  /// `milestone`.
  final bool milestone;
}

/// A section of a gantt chart with its tasks.
class MermaidGanttSection {
  /// The section [name].
  MermaidGanttSection(this.name);

  /// Its name ('' for the tasks before any section).
  final String name;

  /// Its tasks, in order.
  final tasks = <MermaidTask>[];
}

/// A gantt chart (`gantt`).
final class MermaidGantt extends MermaidDiagram {
  /// A gantt chart titled [title].
  MermaidGantt([this.title]);

  /// Its title, or null.
  String? title;

  /// Its sections, in order.
  final sections = <MermaidGanttSection>[];

  /// The earliest start of its tasks.
  DateTime? get start => _bound((t) => t.start, (a, b) => a.isBefore(b));

  /// The latest end of its tasks.
  DateTime? get end => _bound((t) => t.end, (a, b) => a.isAfter(b));

  DateTime? _bound(
    DateTime Function(MermaidTask) of,
    bool Function(DateTime, DateTime) better,
  ) {
    DateTime? best;
    for (final s in sections) {
      for (final t in s.tasks) {
        final v = of(t);
        if (best == null || better(v, best)) best = v;
      }
    }
    return best;
  }
}
