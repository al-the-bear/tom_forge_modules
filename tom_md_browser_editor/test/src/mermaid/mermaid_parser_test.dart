// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/src/mermaid/mermaid_layout.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

void main() {
  group('parseMermaid flowcharts', () {
    test('MER-1: nodes with their shapes and labels, edges with their style, '
        'ends and labels, chains and &', () {
      final d =
          parseMermaid('''
flowchart LR
    %% a comment
    A[Start] --> B{Valid?}
    B -->|yes| C(Process) & D([Stadium])
    B -- no --> E[(Store)]
    C ==> F((Done)); D -.-> A
    E --- G{{Hex}} --o H>Flag] --x I[[Sub]]
    J[/Para/] <--> K[/Trap\\]
    L~~~M
''')
              as MermaidFlowchart;
      expect(d.direction, MermaidDirection.leftRight);
      String shape(String id) => d.nodes[id]!.shape.name;
      expect(
        {for (final id in 'ABCDEFGHIJK'.split('')) id: shape(id)},
        {
          'A': 'rectangle', 'B': 'diamond', 'C': 'rounded', 'D': 'stadium', //
          'E': 'cylinder', 'F': 'circle', 'G': 'hexagon', 'H': 'flag',
          'I': 'subroutine', 'J': 'parallelogram', 'K': 'trapezoid',
        },
      );
      expect(d.nodes['B']!.label, 'Valid?');
      String edge(MermaidEdge e) =>
          '${e.from}${e.style.name[0]}${e.start.name[0]}${e.end.name[0]}${e.to}:${e.label ?? ''}';
      expect(d.edges.map(edge), [
        'AsnaB:', // A --> B: solid, no start, arrow end
        'BsnaC:yes',
        'BsnaD:yes',
        'BsnaE:no',
        'CtnaF:',
        'DdnaA:',
        'EsnnG:',
        'GsncH:',
        'HsncI:',
        'JsaaK:',
        'LinnM:',
      ]);
    });

    test(
      'MER-2: subgraphs hold their nodes; a quoted label keeps its brackets',
      () {
        final d =
            parseMermaid(
                  'graph TD\nsubgraph one [First group]\n  a["x [y]"] --> b\nend\nb --> c',
                )
                as MermaidFlowchart;
        expect(d.direction, MermaidDirection.topDown);
        expect(d.subgraphs.single.title, 'First group');
        expect(d.subgraphs.single.nodes, ['a', 'b']);
        expect(d.nodes['a']!.label, 'x [y]');
      },
    );

    test('MER-3: the layout ranks nodes along the direction and keeps them '
        'apart; a cycle is laid out', () {
      Size measure(String s) => Size(8.0 * s.length, 14);
      final td =
          parseMermaid('graph TD\nA --> B --> C\nA --> C\nC --> A')
              as MermaidFlowchart;
      final l = MermaidFlowLayout.of(td, measure);
      expect(l.nodes['A']!.center.dy, lessThan(l.nodes['B']!.center.dy));
      expect(l.nodes['B']!.center.dy, lessThan(l.nodes['C']!.center.dy));
      expect(l.edges, hasLength(4));
      final lr = parseMermaid('graph LR\nA --> B\nA --> C') as MermaidFlowchart;
      final h = MermaidFlowLayout.of(lr, measure);
      expect(h.nodes['A']!.center.dx, lessThan(h.nodes['B']!.center.dx));
      expect(h.nodes['B']!.overlaps(h.nodes['C']!), isFalse);
      final bt = MermaidFlowLayout.of(
        parseMermaid('graph BT\nA --> B') as MermaidFlowchart,
        measure,
      );
      expect(bt.nodes['A']!.center.dy, greaterThan(bt.nodes['B']!.center.dy));
      for (final r in [...l.nodes.values, ...h.nodes.values]) {
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.top, greaterThanOrEqualTo(0));
      }
    });
  });

  group('parseMermaid other types', () {
    test('MER-4: a state diagram is a flowchart with start and end points', () {
      final d =
          parseMermaid(
                'stateDiagram-v2\n[*] --> Draft\nDraft --> Review : submit\nReview --> [*]',
              )
              as MermaidFlowchart;
      expect(
        d.nodes.values.where((n) => n.shape == MermaidNodeShape.point),
        hasLength(2),
      );
      expect(d.edges.map((e) => e.label), [null, 'submit', null]);
    });

    test('MER-5: a sequence diagram: participants, messages, notes, frames, '
        'numbering', () {
      final d =
          parseMermaid('''
sequenceDiagram
  autonumber
  participant U as User
  actor S
  U->>S: request
  loop every minute
    S-->>U: response
  end
  Note over U,S: both online
  S-xU: lost
''')
              as MermaidSequenceDiagram;
      expect(d.participants.keys, ['U', 'S']);
      expect(d.participants['S']!.actor, isTrue);
      final messages = d.rows.whereType<MermaidMessage>().toList();
      expect(messages.map((m) => (m.from, m.to, m.dotted, m.end, m.number)), [
        ('U', 'S', false, MermaidEdgeEnd.arrow, 1),
        ('S', 'U', true, MermaidEdgeEnd.arrow, 2),
        ('S', 'U', false, MermaidEdgeEnd.cross, 3),
      ]);
      expect(
        d.rows.whereType<MermaidFrameStart>().single.title,
        'every minute',
      );
      expect(d.rows.whereType<MermaidNote>().single.participants, ['U', 'S']);
    });

    test('MER-6: a pie chart; other types are unsupported; bad lines are '
        'reported with their line', () {
      final pie =
          parseMermaid('pie title Shares\n"A" : 40\n"B" : 60.5')
              as MermaidPieChart;
      expect(pie.title, 'Shares');
      expect(pie.slices, [('A', 40.0), ('B', 60.5)]);
      expect(
        (parseMermaid('journey\ntitle x') as MermaidUnsupported).type,
        'journey',
      );
      final bad =
          parseMermaid('sequenceDiagram\nA->>B: ok\nthis is no message')
              as MermaidInvalid;
      expect(
        (bad.line, bad.problem, bad.detail),
        (2, MermaidProblem.unreadable, 'this is no message'),
      );
      expect(parseMermaid('  \n%% only'), isA<MermaidInvalid>());
    });
  });
}
