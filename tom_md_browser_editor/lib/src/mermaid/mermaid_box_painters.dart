// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Class and entity-relationship diagrams, laid out by the flowchart layout
/// (each class or entity a node whose size is its box with its members),
/// and gantt charts on a time axis.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'mermaid_layout.dart';
import 'mermaid_model.dart';
import 'mermaid_painters.dart';

TextPainter _left(String s, TextStyle style) => TextPainter(
  text: TextSpan(text: s, style: style),
  textDirection: TextDirection.ltr,
)..layout(maxWidth: 320);

Paint _stroke(Color c, {double width = 1.4}) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

Paint _fill(Color c) => Paint()..color = c;

void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
  const dash = 5.0, gap = 4.0;
  final d = b - a;
  final length = d.distance;
  if (length == 0) return;
  final u = d / length;
  for (var t = 0.0; t < length; t += dash + gap) {
    canvas.drawLine(a + u * t, a + u * math.min(t + dash, length), paint);
  }
}

/// A line of [points], dashed when [dashed].
void _polyline(Canvas canvas, List<Offset> points, Paint paint, bool dashed) {
  for (var i = 0; i + 1 < points.length; i++) {
    if (dashed) {
      _dashedLine(canvas, points[i], points[i + 1], paint);
    } else {
      canvas.drawLine(points[i], points[i + 1], paint);
    }
  }
}

/// [text] centred on [at] over a box in [background].
void _tag(Canvas canvas, String text, Offset at, MermaidStyle style) {
  if (text.isEmpty) return;
  final t = _left(text, style.text);
  final box = Rect.fromCenter(
    center: at,
    width: t.width + 6,
    height: t.height + 2,
  );
  canvas.drawRect(box, _fill(style.groupFill));
  t.paint(canvas, box.topLeft + const Offset(3, 1));
  t.dispose();
}

/// One compartment line of a box: its text and whether it is bold.
typedef _Row = (String text, bool bold);

/// The compartments of a box (each a list of rows) measured: its size and
/// where each compartment starts.
class _Box {
  _Box(this.compartments, TextStyle style) {
    var width = 80.0, height = 0.0;
    for (final rows in compartments) {
      height += _pad;
      for (final (text, bold) in rows) {
        final t = _left(text, bold ? _bold(style) : style);
        width = math.max(width, t.width + 2 * _inset);
        height += t.height;
        t.dispose();
      }
      height += _pad;
    }
    size = Size(width, math.max(height, 28));
  }

  static const _pad = 5.0;
  static const _inset = 10.0;
  static TextStyle _bold(TextStyle s) =>
      s.copyWith(fontWeight: FontWeight.bold);

  final List<List<_Row>> compartments;
  late final Size size;

  /// Draws the box in [r]: the first compartment centred, the others left
  /// aligned, a line between each two.
  void paint(Canvas canvas, Rect r, MermaidStyle style) {
    canvas
      ..drawRect(r, _fill(style.fill))
      ..drawRect(r, _stroke(style.line));
    var y = r.top;
    for (var c = 0; c < compartments.length; c++) {
      if (c > 0) {
        canvas.drawLine(
          Offset(r.left, y),
          Offset(r.right, y),
          _stroke(style.line, width: 1),
        );
      }
      y += _pad;
      for (final (text, bold) in compartments[c]) {
        final t = _left(text, bold ? _bold(style.text) : style.text);
        final x = c == 0 ? r.center.dx - t.width / 2 : r.left + _inset;
        t.paint(canvas, Offset(x, y));
        y += t.height;
        t.dispose();
      }
      y += _pad;
    }
  }
}

/// A flowchart of [ids] joined by [links] (from, to), for the layout.
MermaidFlowchart _proxy(
  MermaidDirection direction,
  Iterable<String> ids,
  Iterable<(String, String)> links,
) {
  final chart = MermaidFlowchart(direction);
  for (final id in ids) {
    chart.nodes[id] = MermaidNode(id);
  }
  for (final (a, b) in links) {
    chart.edges.add(MermaidEdge(a, b, end: MermaidEdgeEnd.none));
  }
  return chart;
}

// ---------------------------------------------------------------------------
// Class diagrams.
// ---------------------------------------------------------------------------

/// Draws a class diagram: each class a box of its name (and annotation),
/// attributes and methods; each relation a line with its marker, its
/// cardinalities at its ends and its label in the middle.
class MermaidClassPainter extends CustomPainter {
  /// Lays [diagram] out and draws it in [style].
  factory MermaidClassPainter(MermaidClassDiagram diagram, MermaidStyle style) {
    final boxes = {
      for (final c in diagram.classes.values)
        c.name: _Box([
          [
            if (c.annotation != null) ('«${c.annotation}»', false),
            (c.name, true),
          ],
          [for (final a in c.attributes) (a, false)],
          [for (final m in c.methods) (m, false)],
        ], style.text),
    };
    final layout = MermaidFlowLayout.of(
      _proxy(diagram.direction, diagram.classes.keys, [
        for (final r in diagram.relations) (r.from, r.to),
      ]),
      mermaidMeasure(style.text),
      nodeSize: (id) => boxes[id]?.size,
    );
    return MermaidClassPainter._(diagram, style, boxes, layout);
  }

  MermaidClassPainter._(this.diagram, this.style, this._boxes, this.layout);

  /// The diagram.
  final MermaidClassDiagram diagram;

  /// The colours.
  final MermaidStyle style;

  final Map<String, _Box> _boxes;

  /// Where each class and relation is.
  final MermaidFlowLayout layout;

  /// The size the diagram takes.
  Size get size => layout.size;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < diagram.relations.length; i++) {
      final r = diagram.relations[i];
      final points = layout.edges[i].$2;
      _polyline(canvas, points, _stroke(style.line), r.dashed);
      final (tip, from) = r.atFrom
          ? (points.first, points[1])
          : (points.last, points[points.length - 2]);
      _marker(canvas, tip, from, r.kind);
      _cardinality(canvas, r.fromCardinality, points.first, points[1]);
      _cardinality(
        canvas,
        r.toCardinality,
        points.last,
        points[points.length - 2],
      );
      final label = r.label;
      if (label != null) {
        _tag(canvas, label, (points.first + points.last) / 2, style);
      }
    }
    for (final MapEntry(key: id, value: rect) in layout.nodes.entries) {
      _boxes[id]!.paint(canvas, rect, style);
    }
  }

  void _cardinality(Canvas canvas, String? text, Offset end, Offset towards) {
    if (text == null || text.isEmpty) return;
    final d = towards - end;
    if (d.distance == 0) return;
    final u = d / d.distance;
    final n = Offset(-u.dy, u.dx);
    _tag(canvas, text, end + u * 16 + n * 10, style);
  }

  void _marker(Canvas canvas, Offset tip, Offset from, MermaidRelationKind k) {
    final d = tip - from;
    if (d.distance == 0) return;
    final u = d / d.distance;
    final n = Offset(-u.dy, u.dx);
    Path poly(List<Offset> ps) => Path()
      ..moveTo(ps.first.dx, ps.first.dy)
      ..addPolygon(ps, true);
    switch (k) {
      case MermaidRelationKind.inheritance || MermaidRelationKind.realization:
        final p = poly([tip, tip - u * 12 + n * 7, tip - u * 12 - n * 7]);
        canvas
          ..drawPath(p, _fill(style.fill))
          ..drawPath(p, _stroke(style.line));
      case MermaidRelationKind.composition || MermaidRelationKind.aggregation:
        final p = poly([
          tip,
          tip - u * 8 + n * 5,
          tip - u * 16,
          tip - u * 8 - n * 5,
        ]);
        canvas
          ..drawPath(
            p,
            _fill(
              k == MermaidRelationKind.composition ? style.line : style.fill,
            ),
          )
          ..drawPath(p, _stroke(style.line));
      case MermaidRelationKind.association || MermaidRelationKind.dependency:
        canvas
          ..drawLine(tip, tip - u * 10 + n * 6, _stroke(style.line))
          ..drawLine(tip, tip - u * 10 - n * 6, _stroke(style.line));
      case MermaidRelationKind.link || MermaidRelationKind.dashedLink:
        break;
    }
  }

  @override
  bool shouldRepaint(MermaidClassPainter old) =>
      old.diagram != diagram || old.style != style;
}

// ---------------------------------------------------------------------------
// Entity-relationship diagrams.
// ---------------------------------------------------------------------------

/// Draws an entity-relationship diagram: each entity a box of its name and
/// attributes (type, name, keys, comment); each relationship a line —
/// dashed when not identifying — with crow's feet for its cardinalities and
/// its label in the middle.
class MermaidErPainter extends CustomPainter {
  /// Lays [diagram] out and draws it in [style].
  factory MermaidErPainter(MermaidErDiagram diagram, MermaidStyle style) {
    final boxes = {
      for (final e in diagram.entities.values)
        e.name: _Box([
          [(e.name, true)],
          if (e.attributes.isNotEmpty)
            [
              for (final a in e.attributes)
                (
                  [
                    a.type,
                    a.name,
                    if (a.keys.isNotEmpty) a.keys.join(', '),
                    if (a.comment != null) '"${a.comment}"',
                  ].join('  '),
                  false,
                ),
            ],
        ], style.text),
    };
    final layout = MermaidFlowLayout.of(
      _proxy(diagram.direction, diagram.entities.keys, [
        for (final r in diagram.relationships) (r.from, r.to),
      ]),
      mermaidMeasure(style.text),
      nodeSize: (id) => boxes[id]?.size,
    );
    return MermaidErPainter._(diagram, style, boxes, layout);
  }

  MermaidErPainter._(this.diagram, this.style, this._boxes, this.layout);

  /// The diagram.
  final MermaidErDiagram diagram;

  /// The colours.
  final MermaidStyle style;

  final Map<String, _Box> _boxes;

  /// Where each entity and relationship is.
  final MermaidFlowLayout layout;

  /// The size the diagram takes.
  Size get size => layout.size;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < diagram.relationships.length; i++) {
      final r = diagram.relationships[i];
      final points = layout.edges[i].$2;
      _polyline(canvas, points, _stroke(style.line), !r.identifying);
      _crowsFoot(canvas, points.first, points[1], r.fromCardinality);
      _crowsFoot(
        canvas,
        points.last,
        points[points.length - 2],
        r.toCardinality,
      );
      _tag(canvas, r.label, (points.first + points.last) / 2, style);
    }
    for (final MapEntry(key: id, value: rect) in layout.nodes.entries) {
      _boxes[id]!.paint(canvas, rect, style);
    }
  }

  /// The cardinality marks at the end [at] of a line coming from
  /// [towards]: a bar for one, a circle for zero, a crow's foot for many.
  void _crowsFoot(
    Canvas canvas,
    Offset at,
    Offset towards,
    MermaidCardinality c,
  ) {
    final d = towards - at;
    if (d.distance == 0) return;
    final u = d / d.distance;
    final n = Offset(-u.dy, u.dx);
    final paint = _stroke(style.line);
    void bar(double t) =>
        canvas.drawLine(at + u * t + n * 6, at + u * t - n * 6, paint);
    void circle(double t) {
      canvas
        ..drawCircle(at + u * t, 4, _fill(style.fill))
        ..drawCircle(at + u * t, 4, paint);
    }

    void foot() => canvas
      ..drawLine(at + u * 10, at + n * 7, paint)
      ..drawLine(at + u * 10, at - n * 7, paint);
    switch (c) {
      case MermaidCardinality.exactlyOne:
        bar(6);
        bar(11);
      case MermaidCardinality.zeroOrOne:
        bar(6);
        circle(15);
      case MermaidCardinality.oneOrMore:
        foot();
        bar(14);
      case MermaidCardinality.zeroOrMore:
        foot();
        circle(18);
    }
  }

  @override
  bool shouldRepaint(MermaidErPainter old) =>
      old.diagram != diagram || old.style != style;
}

// ---------------------------------------------------------------------------
// Gantt charts.
// ---------------------------------------------------------------------------

/// Draws a gantt chart: the title, a date axis, each section a band with
/// its name and each task a bar on its row from its start to its end — done
/// tasks quiet, active and critical ones in their colours, a milestone a
/// diamond — its name beside it.
class MermaidGanttPainter extends CustomPainter {
  /// Lays [chart] out and draws it in [style].
  MermaidGanttPainter(this.chart, this.style) {
    final measure = mermaidMeasure(style.text);
    var names = 0.0;
    for (final s in chart.sections) {
      names = math.max(names, measure(s.name).width);
    }
    _labels = names == 0 ? 0 : names + 16;
    _top = (chart.title == null ? 0 : measure(chart.title!).height + 10) + 24;
    final start = chart.start, end = chart.end;
    _start = start;
    final span = start == null || end == null
        ? 1.0
        : math.max(1.0, end.difference(start).inMinutes / 1440);
    _dayWidth = (640 / span).clamp(4.0, 48.0);
    final rows = chart.sections.fold(0, (n, s) => n + s.tasks.length);
    var right = 0.0;
    for (final s in chart.sections) {
      for (final t in s.tasks) {
        right = math.max(right, _x(t.end) + 8 + measure(t.name).width);
      }
    }
    size = Size(
      math.max(_margin + _labels + span * _dayWidth, right) + _margin,
      _top + rows * _row + _margin,
    );
  }

  /// The chart.
  final MermaidGantt chart;

  /// The colours.
  final MermaidStyle style;

  static const _margin = 12.0;
  static const _row = 26.0;

  late final double _labels, _top, _dayWidth;
  DateTime? _start;

  /// The size the chart takes.
  late final Size size;

  double _x(DateTime t) =>
      _margin +
      _labels +
      (_start == null ? 0 : t.difference(_start!).inMinutes / 1440) * _dayWidth;

  static String _date(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  @override
  void paint(Canvas canvas, Size size) {
    final title = chart.title;
    if (title != null) {
      final t = _left(title, style.text.copyWith(fontWeight: FontWeight.bold));
      t.paint(canvas, Offset(size.width / 2 - t.width / 2, 4));
      t.dispose();
    }
    final start = chart.start, end = chart.end;
    if (start == null || end == null) return;
    _bands(canvas, size);
    _axis(canvas, start, end, size.height - _margin);
    var y = _top;
    for (final task in chart.sections.expand((s) => s.tasks)) {
      _task(canvas, task, y);
      y += _row;
    }
  }

  /// Each section's band (every other one shaded) and name.
  void _bands(Canvas canvas, Size size) {
    var y = _top;
    for (var s = 0; s < chart.sections.length; s++) {
      final section = chart.sections[s];
      final height = section.tasks.length * _row;
      if (s.isOdd) {
        canvas.drawRect(
          Rect.fromLTWH(_margin, y, size.width - 2 * _margin, height),
          _fill(style.groupFill),
        );
      }
      if (section.name.isNotEmpty) {
        final t = _left(section.name, style.text);
        t.paint(canvas, Offset(_margin, y + height / 2 - t.height / 2));
        t.dispose();
      }
      y += height;
    }
  }

  /// The date axis: a grid line and a date at every tick, the ticks a day,
  /// days, a week, weeks or months apart — as close as the dates fit.
  void _axis(Canvas canvas, DateTime start, DateTime end, double bottom) {
    final small = style.text.copyWith(fontSize: 10);
    final width = mermaidMeasure(small)(_date(start)).width + 8;
    const steps = [1, 2, 7, 14, 30, 61, 91, 182, 365];
    final step = steps.firstWhere(
      (d) => d * _dayWidth >= width,
      orElse: () => steps.last,
    );
    final grid = _stroke(style.line.withValues(alpha: 0.25), width: 1);
    for (var t = start; !t.isAfter(end); t = t.add(Duration(days: step))) {
      final x = _x(t);
      canvas.drawLine(Offset(x, _top - 4), Offset(x, bottom), grid);
      final label = _left(_date(t), small);
      label.paint(canvas, Offset(x - label.width / 2, _top - 18));
      label.dispose();
    }
  }

  void _task(Canvas canvas, MermaidTask task, double y) {
    final palette = style.palette;
    final color = task.critical
        ? palette[3 % palette.length]
        : task.active
        ? palette[1 % palette.length]
        : palette[0];
    final x0 = _x(task.start), x1 = _x(task.end);
    final mid = y + _row / 2;
    double after;
    if (task.milestone) {
      const k = 7.0;
      final p = Path()
        ..moveTo(x0, mid - k)
        ..lineTo(x0 + k, mid)
        ..lineTo(x0, mid + k)
        ..lineTo(x0 - k, mid)
        ..close();
      canvas.drawPath(p, _fill(color));
      after = x0 + k + 6;
    } else {
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTRB(x0, y + 5, math.max(x1, x0 + 2), y + _row - 5),
        const Radius.circular(3),
      );
      if (task.done) {
        canvas
          ..drawRRect(bar, _fill(style.fill))
          ..drawRRect(bar, _stroke(color));
      } else {
        canvas.drawRRect(bar, _fill(color.withValues(alpha: 0.85)));
      }
      after = bar.right + 6;
    }
    final t = _left(task.name, style.text);
    t.paint(canvas, Offset(after, mid - t.height / 2));
    t.dispose();
  }

  @override
  bool shouldRepaint(MermaidGanttPainter old) =>
      old.chart != chart || old.style != style;
}
