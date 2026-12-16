// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'mermaid_layout.dart';
import 'mermaid_model.dart';

/// The colours and text style a diagram is drawn with.
class MermaidStyle {
  /// A style of [text] with [line] strokes, [fill] boxes and [accent]
  /// highlights; [palette] colours pie slices.
  const MermaidStyle({
    required this.text,
    required this.line,
    required this.fill,
    required this.groupFill,
    required this.noteFill,
    required this.palette,
  });

  /// The labels' style.
  final TextStyle text;

  /// Lines, outlines and arrowheads.
  final Color line;

  /// Node and participant boxes.
  final Color fill;

  /// Subgraph and frame boxes.
  final Color groupFill;

  /// Notes.
  final Color noteFill;

  /// Pie slices, in turn.
  final List<Color> palette;
}

TextPainter _text(String s, TextStyle style, {double max = 220}) => TextPainter(
  text: TextSpan(text: s, style: style),
  textAlign: TextAlign.center,
  textDirection: TextDirection.ltr,
)..layout(maxWidth: max);

/// Measures labels as the painters draw them.
Size Function(String) mermaidMeasure(TextStyle style) => (label) {
  final p = _text(label, style);
  final s = p.size;
  p.dispose();
  return s;
};

void _label(Canvas canvas, String s, Offset center, TextStyle style) {
  if (s.isEmpty) return;
  final p = _text(s, style);
  p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
  p.dispose();
}

Paint _stroke(Color c, {double width = 1.4}) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

Paint _filled(Color c) => Paint()..color = c;

void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
  const dash = 5.0, gap = 4.0;
  final d = b - a;
  final length = d.distance;
  if (length == 0) return;
  final u = d / length;
  for (var t = 0.0; t < length; t += dash + gap) {
    canvas.drawLine(a + u * t, a + u * math.min(t + dash, length), paint);
  }
}

void _end(Canvas canvas, Offset tip, Offset from, MermaidEdgeEnd end, Color c) {
  final d = tip - from;
  if (d.distance == 0 || end == MermaidEdgeEnd.none) return;
  final u = d / d.distance;
  final n = Offset(-u.dy, u.dx);
  switch (end) {
    case MermaidEdgeEnd.arrow:
      final path = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((tip - u * 9 + n * 4.5).dx, (tip - u * 9 + n * 4.5).dy)
        ..lineTo((tip - u * 9 - n * 4.5).dx, (tip - u * 9 - n * 4.5).dy)
        ..close();
      canvas.drawPath(path, _filled(c));
    case MermaidEdgeEnd.circle:
      canvas.drawCircle(tip - u * 4, 4, _stroke(c));
    case MermaidEdgeEnd.cross:
      final m = tip - u * 5;
      canvas.drawLine(m - u * 4 - n * 4, m + u * 4 + n * 4, _stroke(c));
      canvas.drawLine(m - u * 4 + n * 4, m + u * 4 - n * 4, _stroke(c));
    case MermaidEdgeEnd.none:
      break;
  }
}

/// Draws a laid-out flowchart.
class MermaidFlowPainter extends CustomPainter {
  /// Draws [chart] laid out as [layout] in [style].
  MermaidFlowPainter(this.chart, this.layout, this.style);

  /// The chart.
  final MermaidFlowchart chart;

  /// Where everything is.
  final MermaidFlowLayout layout;

  /// The colours.
  final MermaidStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (g, r) in layout.groups) {
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(6));
      canvas
        ..drawRRect(rr, _filled(style.groupFill))
        ..drawRRect(rr, _stroke(style.line, width: 1));
      final t = _text(g.title, style.text);
      t.paint(canvas, Offset(r.left + 8, r.top + 4));
      t.dispose();
    }
    for (final (e, points) in layout.edges) {
      final paint = _stroke(
        style.line,
        width: e.style == MermaidLineStyle.thick ? 3 : 1.4,
      );
      for (var i = 0; i + 1 < points.length; i++) {
        if (e.style == MermaidLineStyle.dotted) {
          _dashed(canvas, points[i], points[i + 1], paint);
        } else {
          canvas.drawLine(points[i], points[i + 1], paint);
        }
      }
      _end(canvas, points.last, points[points.length - 2], e.end, style.line);
      _end(canvas, points.first, points[1], e.start, style.line);
      final label = e.label;
      if (label != null && label.isNotEmpty) {
        final mid = points.length == 2
            ? (points[0] + points[1]) / 2
            : points[points.length ~/ 2];
        final t = _text(label, style.text);
        final box = Rect.fromCenter(
          center: mid,
          width: t.width + 8,
          height: t.height + 4,
        );
        canvas.drawRect(box, _filled(style.groupFill));
        t.paint(canvas, box.topLeft + const Offset(4, 2));
        t.dispose();
      }
    }
    for (final MapEntry(key: id, value: box) in layout.nodes.entries) {
      final node = chart.nodes[id]!;
      final path = _outline(node.shape, box);
      if (node.shape == MermaidNodeShape.point) {
        canvas.drawPath(path, _filled(style.line));
        continue;
      }
      canvas
        ..drawPath(
          path,
          _filled(
            node.shape == MermaidNodeShape.note ? style.noteFill : style.fill,
          ),
        )
        ..drawPath(path, _stroke(style.line));
      if (node.shape == MermaidNodeShape.subroutine) {
        canvas
          ..drawLine(
            box.topLeft + const Offset(7, 0),
            box.bottomLeft + const Offset(7, 0),
            _stroke(style.line),
          )
          ..drawLine(
            box.topRight - const Offset(7, 0),
            box.bottomRight - const Offset(7, 0),
            _stroke(style.line),
          );
      }
      _label(canvas, node.label, box.center, style.text);
    }
  }

  static Path _outline(MermaidNodeShape shape, Rect r) {
    final h = r.height;
    switch (shape) {
      case MermaidNodeShape.rounded:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)));
      case MermaidNodeShape.stadium:
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(h / 2)));
      case MermaidNodeShape.circle || MermaidNodeShape.point:
        return Path()..addOval(r);
      case MermaidNodeShape.diamond:
        return Path()
          ..moveTo(r.center.dx, r.top)
          ..lineTo(r.right, r.center.dy)
          ..lineTo(r.center.dx, r.bottom)
          ..lineTo(r.left, r.center.dy)
          ..close();
      case MermaidNodeShape.hexagon:
        final k = h / 2;
        return Path()
          ..moveTo(r.left + k, r.top)
          ..lineTo(r.right - k, r.top)
          ..lineTo(r.right, r.center.dy)
          ..lineTo(r.right - k, r.bottom)
          ..lineTo(r.left + k, r.bottom)
          ..lineTo(r.left, r.center.dy)
          ..close();
      case MermaidNodeShape.parallelogram:
        final k = h / 2;
        return Path()
          ..moveTo(r.left + k, r.top)
          ..lineTo(r.right, r.top)
          ..lineTo(r.right - k, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close();
      case MermaidNodeShape.trapezoid:
        final k = h / 2;
        return Path()
          ..moveTo(r.left + k, r.top)
          ..lineTo(r.right - k, r.top)
          ..lineTo(r.right, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close();
      case MermaidNodeShape.flag:
        return Path()
          ..moveTo(r.left, r.top)
          ..lineTo(r.right, r.top)
          ..lineTo(r.right, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..lineTo(r.left + h / 3, r.center.dy)
          ..close();
      case MermaidNodeShape.cylinder:
        const e = 7.0;
        return Path()
          ..addOval(Rect.fromLTWH(r.left, r.top, r.width, 2 * e))
          ..moveTo(r.left, r.top + e)
          ..lineTo(r.left, r.bottom - e)
          ..arcTo(
            Rect.fromLTWH(r.left, r.bottom - 2 * e, r.width, 2 * e),
            math.pi,
            -math.pi,
            false,
          )
          ..lineTo(r.right, r.top + e);
      case MermaidNodeShape.note:
        // A sheet with its corner turned down.
        const k = 8.0;
        return Path()
          ..moveTo(r.left, r.top)
          ..lineTo(r.right - k, r.top)
          ..lineTo(r.right, r.top + k)
          ..lineTo(r.right, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close();
      case MermaidNodeShape.rectangle || MermaidNodeShape.subroutine:
        return Path()..addRect(r);
    }
  }

  @override
  bool shouldRepaint(MermaidFlowPainter old) =>
      old.chart != chart || old.style != style;
}

/// A sequence diagram laid out and drawn.
class MermaidSequencePainter extends CustomPainter {
  /// Lays [diagram] out in [style].
  MermaidSequencePainter(this.diagram, this.style) {
    _layout();
  }

  /// The diagram.
  final MermaidSequenceDiagram diagram;

  /// The colours.
  final MermaidStyle style;

  /// The size it needs.
  late final Size size;

  final _x = <String, double>{};
  late final double _head;
  static const _row = 38.0;
  static const _margin = 16.0;

  void _layout() {
    final measure = mermaidMeasure(style.text);
    final ids = diagram.participants.keys.toList();
    final widths = [
      for (final id in ids) measure(diagram.participants[id]!.label).width + 24,
    ];
    // The gap after each participant: wide enough for the messages between
    // it and the next.
    final gaps = List.filled(ids.length, 40.0);
    for (final row in diagram.rows) {
      if (row is! MermaidMessage) continue;
      final a = ids.indexOf(row.from), b = ids.indexOf(row.to);
      if (a < 0 || b < 0) continue;
      final lo = math.min(a, b), hi = math.max(a, b);
      final need = measure(row.text).width + 24;
      if (lo == hi) {
        gaps[lo] = math.max(gaps[lo], need);
        continue;
      }
      final per = need / (hi - lo);
      for (var i = lo; i < hi; i++) {
        gaps[i] = math.max(gaps[i], per);
      }
    }
    var x = _margin;
    for (var i = 0; i < ids.length; i++) {
      _x[ids[i]] = x + widths[i] / 2;
      x += widths[i] + gaps[i];
    }
    _head =
        ids.fold<double>(
          0,
          (h, id) =>
              math.max(h, measure(diagram.participants[id]!.label).height),
        ) +
        16;
    size = Size(
      math.max(x - (ids.isEmpty ? 0 : gaps.last) + _margin, 80),
      _margin * 2 + _head * 2 + diagram.rows.length * _row + 8,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ids = diagram.participants.keys.toList();
    final bottom = this.size.height - _margin - _head;
    void head(String id, double top) {
      final p = diagram.participants[id]!;
      final t = _text(p.label, style.text);
      final r = Rect.fromCenter(
        center: Offset(_x[id]!, top + _head / 2),
        width: t.width + 24,
        height: _head,
      );
      final rr = RRect.fromRectAndRadius(r, Radius.circular(p.actor ? 12 : 3));
      canvas
        ..drawRRect(rr, _filled(style.fill))
        ..drawRRect(rr, _stroke(style.line));
      t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2));
      t.dispose();
    }

    for (final id in ids) {
      _dashed(
        canvas,
        Offset(_x[id]!, _margin + _head),
        Offset(_x[id]!, bottom),
        _stroke(style.line, width: 1),
      );
      head(id, _margin);
      head(id, bottom);
    }
    final frames = <(MermaidFrameStart, double)>[];
    var y = _margin + _head + 8;
    for (final row in diagram.rows) {
      y += _row;
      switch (row) {
        case MermaidMessage():
          _message(canvas, row, y);
        case MermaidNote():
          _note(canvas, row, y);
        case MermaidFrameStart(divider: false):
          frames.add((row, y - _row + 6));
        case MermaidFrameStart():
          final left = _margin / 2, right = this.size.width - _margin / 2;
          _dashed(
            canvas,
            Offset(left, y - _row / 2),
            Offset(right, y - _row / 2),
            _stroke(style.line, width: 1),
          );
          _label(
            canvas,
            '[${row.title}]',
            Offset((left + right) / 2, y - _row / 2 + 9),
            style.text,
          );
        case MermaidFrameEnd():
          if (frames.isEmpty) break;
          final (start, top) = frames.removeLast();
          final inset = 4.0 * frames.length;
          final r = Rect.fromLTRB(
            _margin / 2 + inset,
            top,
            this.size.width - _margin / 2 - inset,
            y - _row / 2,
          );
          canvas.drawRect(r, _stroke(style.line, width: 1));
          final t = _text('${start.kind} ${start.title}'.trim(), style.text);
          canvas.drawRect(
            Rect.fromLTWH(r.left, r.top, t.width + 8, t.height + 4),
            _filled(style.groupFill),
          );
          t.paint(canvas, r.topLeft + const Offset(4, 2));
          t.dispose();
      }
    }
  }

  void _message(Canvas canvas, MermaidMessage m, double y) {
    final a = _x[m.from]!, b = _x[m.to]!;
    final paint = _stroke(style.line);
    final text = m.number == null ? m.text : '${m.number}. ${m.text}';
    if (a == b) {
      final path = Path()
        ..moveTo(a, y - 10)
        ..lineTo(a + 30, y - 10)
        ..lineTo(a + 30, y + 4)
        ..lineTo(a, y + 4);
      canvas.drawPath(path, paint);
      _end(canvas, Offset(a, y + 4), Offset(a + 30, y + 4), m.end, style.line);
      final t = _text(text, style.text);
      t.paint(canvas, Offset(a + 36, y - 10 - t.height / 2));
      t.dispose();
      return;
    }
    if (m.dotted) {
      _dashed(canvas, Offset(a, y), Offset(b, y), paint);
    } else {
      canvas.drawLine(Offset(a, y), Offset(b, y), paint);
    }
    _end(canvas, Offset(b, y), Offset(a, y), m.end, style.line);
    final t = _text(text, style.text);
    t.paint(canvas, Offset((a + b) / 2 - t.width / 2, y - t.height - 2));
    t.dispose();
  }

  void _note(Canvas canvas, MermaidNote n, double y) {
    final xs = n.participants.map((p) => _x[p]!).toList();
    final t = _text(n.text, style.text);
    final w = t.width + 16;
    final Rect r;
    switch (n.placement) {
      case 'left of':
        r = Rect.fromLTWH(xs.first - w - 8, y - t.height - 4, w, t.height + 8);
      case 'right of':
        r = Rect.fromLTWH(xs.first + 8, y - t.height - 4, w, t.height + 8);
      default:
        final lo = xs.reduce(math.min), hi = xs.reduce(math.max);
        final width = math.max(w, hi - lo + 40);
        r = Rect.fromCenter(
          center: Offset((lo + hi) / 2, y - t.height / 2),
          width: width,
          height: t.height + 8,
        );
    }
    canvas
      ..drawRect(r, _filled(style.noteFill))
      ..drawRect(r, _stroke(style.line, width: 1));
    t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2));
    t.dispose();
  }

  @override
  bool shouldRepaint(MermaidSequencePainter old) =>
      old.diagram != diagram || old.style != style;
}

/// A pie chart with its legend.
class MermaidPiePainter extends CustomPainter {
  /// Draws [chart] in [style].
  MermaidPiePainter(this.chart, this.style);

  /// The chart.
  final MermaidPieChart chart;

  /// The colours.
  final MermaidStyle style;

  /// The size it needs.
  Size get size {
    final measure = mermaidMeasure(style.text);
    final legend = chart.slices.fold<double>(
      0,
      (w, s) => math.max(w, measure('${s.$1} (${_fmt(s.$2)})').width),
    );
    final title = chart.title == null ? 0.0 : measure(chart.title!).height + 8;
    return Size(
      220 + 24 + legend + 32,
      math.max(220.0, chart.slices.length * 20.0) + title + 16,
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void paint(Canvas canvas, Size size) {
    var top = 8.0;
    if (chart.title != null) {
      final t = _text(chart.title!, style.text);
      t.paint(canvas, Offset(8, top));
      top += t.height + 8;
      t.dispose();
    }
    final total = chart.slices.fold<double>(0, (s, x) => s + x.$2);
    final circle = Rect.fromLTWH(8, top, 220, 220);
    var angle = -math.pi / 2;
    for (var i = 0; i < chart.slices.length; i++) {
      final (label, value) = chart.slices[i];
      final sweep = total == 0 ? 0.0 : value / total * 2 * math.pi;
      final color = style.palette[i % style.palette.length];
      canvas
        ..drawArc(circle, angle, sweep, true, _filled(color))
        ..drawArc(circle, angle, sweep, true, _stroke(style.fill, width: 1.5));
      angle += sweep;
      final ly = top + i * 20.0;
      canvas.drawRect(Rect.fromLTWH(244, ly + 3, 12, 12), _filled(color));
      final t = _text('$label (${_fmt(value)})', style.text, max: 400);
      t.paint(canvas, Offset(262, ly));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(MermaidPiePainter old) =>
      old.chart != chart || old.style != style;
}
