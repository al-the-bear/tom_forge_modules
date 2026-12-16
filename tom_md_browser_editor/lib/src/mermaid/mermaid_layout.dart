// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:math' as math;
import 'dart:ui';

import 'mermaid_model.dart';

/// A flowchart laid out: where each node, edge and group is.
class MermaidFlowLayout {
  MermaidFlowLayout._(this.size, this.nodes, this.edges, this.groups);

  /// The whole diagram's size.
  final Size size;

  /// Each node's box, by id.
  final Map<String, Rect> nodes;

  /// Each drawn edge's points, from its start to its end, with the edge.
  final List<(MermaidEdge, List<Offset>)> edges;

  /// Each group's box with its title.
  final List<(MermaidSubgraph, Rect)> groups;

  /// The space between ranks.
  static const rankGap = 56.0;

  /// The space between nodes of a rank.
  static const nodeGap = 36.0;

  /// The margin around the diagram.
  static const margin = 16.0;

  /// Lays [chart] out; [measure] answers a label's size (text only).
  /// [nodeSize] answers a node's whole size where it is not its label's
  /// (a class's or an entity's box with its members).
  static MermaidFlowLayout of(
    MermaidFlowchart chart,
    Size Function(String label) measure, {
    Size? Function(String id)? nodeSize,
  }) {
    final ids = chart.nodes.keys.toList();
    final sizes = {
      for (final id in ids)
        id: nodeSize?.call(id) ?? _nodeSize(chart.nodes[id]!, measure),
    };
    final ranks = _ranks(ids, chart.edges);
    final layers = _order(ids, ranks, chart.edges);
    final horizontal = chart.direction.horizontal;
    // Lay out as top-down; a horizontal chart swaps the axes of each size.
    Size along(Size s) => horizontal ? Size(s.height, s.width) : s;
    final centers = <String, Offset>{};
    var y = margin;
    var widest = 0.0;
    final widths = <double>[];
    for (final layer in layers) {
      var w = 0.0;
      for (final id in layer) {
        w += along(sizes[id]!).width;
      }
      w += nodeGap * math.max(0, layer.length - 1);
      widths.add(w);
      widest = math.max(widest, w);
    }
    for (var r = 0; r < layers.length; r++) {
      final layer = layers[r];
      final height = layer.fold<double>(
        0,
        (h, id) => math.max(h, along(sizes[id]!).height),
      );
      var x = margin + (widest - widths[r]) / 2;
      for (final id in layer) {
        final s = along(sizes[id]!);
        centers[id] = Offset(x + s.width / 2, y + height / 2);
        x += s.width + nodeGap;
      }
      y += height + rankGap;
    }
    _straighten(layers, centers, sizes, along, chart.edges);
    var size = Size(
      widest + 2 * margin,
      math.max(2 * margin, y - rankGap + margin),
    );
    // Back to the chart's own direction.
    Offset place(Offset c) {
      var p = horizontal ? Offset(c.dy, c.dx) : c;
      final full = horizontal ? Size(size.height, size.width) : size;
      if (chart.direction == MermaidDirection.bottomUp) {
        p = Offset(p.dx, full.height - p.dy);
      } else if (chart.direction == MermaidDirection.rightLeft) {
        p = Offset(full.width - p.dx, p.dy);
      }
      return p;
    }

    final boxes = <String, Rect>{
      for (final id in ids)
        id: Rect.fromCenter(
          center: place(centers[id]!),
          width: sizes[id]!.width,
          height: sizes[id]!.height,
        ),
    };
    if (horizontal) size = Size(size.height, size.width);
    final groups = <(MermaidSubgraph, Rect)>[];
    for (final g in chart.subgraphs) {
      final inside = g.nodes.map((id) => boxes[id]).whereType<Rect>();
      if (inside.isEmpty) continue;
      final r = inside.reduce((a, b) => a.expandToInclude(b));
      final title = measure(g.title);
      groups.add((
        g,
        Rect.fromLTRB(
          r.left - 12,
          r.top - 18 - title.height,
          r.right + 12,
          r.bottom + 12,
        ),
      ));
    }
    // Groups may reach past the margin: grow the size, shift everything.
    var shift = Offset.zero;
    for (final (_, r) in groups) {
      shift = Offset(
        math.max(shift.dx, margin / 2 - r.left),
        math.max(shift.dy, margin / 2 - r.top),
      );
    }
    if (shift != Offset.zero) {
      boxes.updateAll((_, r) => r.shift(shift));
      for (var i = 0; i < groups.length; i++) {
        groups[i] = (groups[i].$1, groups[i].$2.shift(shift));
      }
      size = Size(size.width + shift.dx, size.height + shift.dy);
    }
    for (final (_, r) in groups) {
      size = Size(
        math.max(size.width, r.right + margin / 2),
        math.max(size.height, r.bottom + margin / 2),
      );
    }
    final edges = <(MermaidEdge, List<Offset>)>[];
    for (final e in chart.edges) {
      if (e.style == MermaidLineStyle.invisible) continue;
      final a = boxes[e.from]!, b = boxes[e.to]!;
      edges.add((e, _route(a, b, chart.nodes[e.from]!, chart.nodes[e.to]!)));
    }
    return MermaidFlowLayout._(size, boxes, edges, groups);
  }

  static Size _nodeSize(MermaidNode node, Size Function(String) measure) {
    if (node.shape == MermaidNodeShape.point) return const Size(16, 16);
    final t = measure(node.label);
    final w = t.width + 28, h = t.height + 18;
    return switch (node.shape) {
      MermaidNodeShape.circle => Size.square(math.max(w, h) + 6),
      MermaidNodeShape.diamond => Size(w * 1.45 + 8, h * 1.6 + 8),
      MermaidNodeShape.hexagon ||
      MermaidNodeShape.parallelogram ||
      MermaidNodeShape.trapezoid => Size(w + h, h),
      MermaidNodeShape.cylinder => Size(w, h + 14),
      _ => Size(math.max(w, 48), h),
    };
  }

  /// Each node's rank: the longest path from a source, back edges of
  /// cycles left out.
  static Map<String, int> _ranks(List<String> ids, List<MermaidEdge> edges) {
    final out = <String, List<String>>{for (final id in ids) id: []};
    for (final e in edges) {
      if (e.from != e.to) out[e.from]!.add(e.to);
    }
    // Back edges: found by a depth-first walk in the order nodes were named.
    final back = <(String, String)>{};
    final state = <String, int>{};
    void walk(String id) {
      state[id] = 1;
      for (final next in out[id]!) {
        if (state[next] == 1) {
          back.add((id, next));
        } else if (state[next] == null) {
          walk(next);
        }
      }
      state[id] = 2;
    }

    for (final id in ids) {
      if (state[id] == null) walk(id);
    }
    final rank = {for (final id in ids) id: 0};
    // Longest path by relaxation (the graph without back edges is acyclic).
    for (var pass = 0; pass < ids.length; pass++) {
      var moved = false;
      for (final id in ids) {
        for (final next in out[id]!) {
          if (back.contains((id, next))) continue;
          if (rank[next]! < rank[id]! + 1) {
            rank[next] = rank[id]! + 1;
            moved = true;
          }
        }
      }
      if (!moved) break;
    }
    return rank;
  }

  /// The nodes of each rank, ordered to cross few edges (barycentres, a few
  /// sweeps down and up).
  static List<List<String>> _order(
    List<String> ids,
    Map<String, int> rank,
    List<MermaidEdge> edges,
  ) {
    final top = rank.values.fold(0, math.max);
    final layers = List.generate(top + 1, (_) => <String>[]);
    for (final id in ids) {
      layers[rank[id]!].add(id);
    }
    final up = <String, List<String>>{for (final id in ids) id: []};
    final down = <String, List<String>>{for (final id in ids) id: []};
    for (final e in edges) {
      if (e.from == e.to) continue;
      down[e.from]!.add(e.to);
      up[e.to]!.add(e.from);
    }
    void sweep(int r, Map<String, List<String>> neighbours, int other) {
      final pos = {
        for (var i = 0; i < layers[other].length; i++) layers[other][i]: i,
      };
      final keyed = <(double, int, String)>[];
      for (var i = 0; i < layers[r].length; i++) {
        final id = layers[r][i];
        final near = neighbours[id]!.where(pos.containsKey).toList();
        final b = near.isEmpty
            ? i.toDouble()
            : near.map((n) => pos[n]!).reduce((a, b) => a + b) / near.length;
        keyed.add((b, i, id));
      }
      keyed.sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
      layers[r] = [for (final k in keyed) k.$3];
    }

    for (var pass = 0; pass < 4; pass++) {
      for (var r = 1; r < layers.length; r++) {
        sweep(r, up, r - 1);
      }
      for (var r = layers.length - 2; r >= 0; r--) {
        sweep(r, down, r + 1);
      }
    }
    return layers;
  }

  /// Moves each node towards the mean of its neighbours across, keeping the
  /// order and the gaps of its rank.
  static void _straighten(
    List<List<String>> layers,
    Map<String, Offset> centers,
    Map<String, Size> sizes,
    Size Function(Size) along,
    List<MermaidEdge> edges,
  ) {
    final near = <String, List<String>>{};
    for (final e in edges) {
      if (e.from == e.to) continue;
      (near[e.from] ??= []).add(e.to);
      (near[e.to] ??= []).add(e.from);
    }
    for (var pass = 0; pass < 3; pass++) {
      for (final layer in layers) {
        final wanted = <double>[
          for (final id in layer)
            (near[id] ?? const []).isEmpty
                ? centers[id]!.dx
                : near[id]!.map((n) => centers[n]!.dx).reduce((a, b) => a + b) /
                      near[id]!.length,
        ];
        // Left to right: no node closer to the previous than the gap.
        double? limit;
        for (var i = 0; i < layer.length; i++) {
          final half = along(sizes[layer[i]]!).width / 2;
          var x = wanted[i];
          if (limit != null) x = math.max(x, limit + half);
          wanted[i] = x;
          limit = x + half + nodeGap;
        }
        for (var i = 0; i < layer.length; i++) {
          final c = centers[layer[i]]!;
          centers[layer[i]] = Offset(wanted[i], c.dy);
        }
      }
    }
    // Nothing left of the margin.
    final left = centers.entries
        .map((e) => e.value.dx - along(sizes[e.key]!).width / 2)
        .fold(double.infinity, math.min);
    if (left.isFinite && left != margin) {
      centers.updateAll((_, c) => Offset(c.dx - left + margin, c.dy));
    }
  }

  /// An edge from box [a] to box [b]: a straight line between their borders;
  /// a loop for a self edge.
  static List<Offset> _route(Rect a, Rect b, MermaidNode na, MermaidNode nb) {
    if (identical(na, nb)) {
      final p = a.topRight;
      return [
        p + const Offset(-8, 0),
        p + const Offset(-8, -18),
        p + const Offset(18, -18),
        p + const Offset(18, 8),
        a.centerRight + const Offset(0, -4),
      ];
    }
    return [_border(a, b.center, na.shape), _border(b, a.center, nb.shape)];
  }

  /// Where the line from [box]'s centre towards [to] leaves its outline.
  static Offset _border(Rect box, Offset to, MermaidNodeShape shape) {
    final c = box.center;
    final d = to - c;
    if (d.distance == 0) return c;
    final hx = box.width / 2, hy = box.height / 2;
    double t;
    switch (shape) {
      case MermaidNodeShape.circle || MermaidNodeShape.point:
        t =
            1 /
            math.sqrt((d.dx * d.dx) / (hx * hx) + (d.dy * d.dy) / (hy * hy));
      case MermaidNodeShape.diamond:
        t = 1 / (d.dx.abs() / hx + d.dy.abs() / hy);
      default:
        t = math.min(
          d.dx == 0 ? double.infinity : hx / d.dx.abs(),
          d.dy == 0 ? double.infinity : hy / d.dy.abs(),
        );
    }
    return c + d * t;
  }
}
