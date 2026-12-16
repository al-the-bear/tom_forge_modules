// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Class, entity-relationship and gantt diagrams read, and composite states
/// and notes of state diagrams.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

void main() {
  group('parseMermaid class diagrams', () {
    test('MER-7: classes with annotations and members, relations with their '
        'kind, cardinalities and labels', () {
      final d =
          parseMermaid('''
classDiagram
    direction LR
    class Animal {
        <<abstract>>
        +String name
        +move(int distance) void
    }
    class List~T~
    Animal <|-- Dog
    Dog "1" *-- "4" Leg : has
    Dog : +bark() void
    Dog : +int age
    Owner o-- Dog
    Dog --> Bone
    Dog ..> Food
    Dog ..|> Pet
    note for Dog "a good boy"
''')
              as MermaidClassDiagram;
      expect(d.direction, MermaidDirection.leftRight);
      final animal = d.classes['Animal']!;
      expect(animal.annotation, 'abstract');
      expect(animal.attributes, ['+String name']);
      expect(animal.methods, ['+move(int distance) void']);
      expect(d.classes['Dog']!.methods, ['+bark() void']);
      expect(d.classes['Dog']!.attributes, ['+int age']);
      expect(d.classes.keys, contains('List<T>'));
      String rel(MermaidRelation r) =>
          '${r.from}-${r.kind.name}${r.atFrom ? '<' : '>'}${r.to}'
          ' ${r.fromCardinality ?? ''}/${r.toCardinality ?? ''}'
          ' ${r.label ?? ''}';
      expect(d.relations.map(rel), [
        'Animal-inheritance<Dog / ',
        'Dog-composition<Leg 1/4 has',
        'Owner-aggregation<Dog / ',
        'Dog-association>Bone / ',
        'Dog-dependency>Food / ',
        'Dog-realization>Pet / ',
      ]);
      expect(d.relations.where((r) => r.dashed).length, 2);
    });

    test('MER-8: an unreadable class diagram line is reported', () {
      final bad =
          parseMermaid('classDiagram\nclass A\nA ?? B') as MermaidInvalid;
      expect((bad.line, bad.problem), (2, MermaidProblem.unreadable));
    });
  });

  group('parseMermaid entity-relationship diagrams', () {
    test('MER-9: relationships with both cardinalities, identifying or not; '
        'entities with typed attributes, keys and comments', () {
      final d =
          parseMermaid('''
erDiagram
    CUSTOMER ||--o{ ORDER : places
    ORDER ||--|{ LINE_ITEM : contains
    CUSTOMER }|..|| DELIVERY_ADDRESS : uses
    PERSON |o--o| PASSPORT : "may hold"
    CUSTOMER {
        string id PK "the customer number"
        string name
        int address FK, UK
    }
''')
              as MermaidErDiagram;
      String rel(MermaidRelationship r) =>
          '${r.from} ${r.fromCardinality.name} '
          '${r.identifying ? '--' : '..'} ${r.toCardinality.name} ${r.to}: '
          '${r.label}';
      expect(d.relationships.map(rel), [
        'CUSTOMER exactlyOne -- zeroOrMore ORDER: places',
        'ORDER exactlyOne -- oneOrMore LINE_ITEM: contains',
        'CUSTOMER oneOrMore .. exactlyOne DELIVERY_ADDRESS: uses',
        'PERSON zeroOrOne -- zeroOrOne PASSPORT: may hold',
      ]);
      final attributes = d.entities['CUSTOMER']!.attributes;
      expect(
        attributes.map((a) => '${a.type} ${a.name} ${a.keys} ${a.comment}'),
        [
          'string id [PK] the customer number',
          'string name [] null',
          'int address [FK, UK] null',
        ],
      );
      expect(d.entities.keys, containsAll(['ORDER', 'PASSPORT']));
    });
  });

  group('parseMermaid gantt charts', () {
    test('MER-10: sections and tasks with tags, ids, dates, durations and '
        '"after"; a milestone ends where it starts', () {
      final d =
          parseMermaid('''
gantt
    title A plan
    dateFormat YYYY-MM-DD
    axisFormat %d.%m
    section One
    Task :done, a1, 2026-01-01, 3d
    Next :active, a2, after a1, 4d
    section Two
    Check :crit, 2026-01-05, 2026-01-07
    Release :milestone, 2026-01-09, 0d
''')
              as MermaidGantt;
      expect(d.title, 'A plan');
      expect(d.sections.map((s) => s.name), ['One', 'Two']);
      String day(DateTime t) => t.toIso8601String().substring(0, 10);
      String task(MermaidTask t) =>
          '${t.name} ${day(t.start)}..${day(t.end)}'
          '${t.done ? ' done' : ''}${t.active ? ' active' : ''}'
          '${t.critical ? ' crit' : ''}${t.milestone ? ' milestone' : ''}';
      expect(d.sections.expand((s) => s.tasks).map(task), [
        'Task 2026-01-01..2026-01-04 done',
        'Next 2026-01-04..2026-01-08 active',
        'Check 2026-01-05..2026-01-07 crit',
        'Release 2026-01-09..2026-01-09 milestone',
      ]);
      expect(d.sections.first.tasks.first.id, 'a1');
      expect(day(d.start!), '2026-01-01');
      expect(day(d.end!), '2026-01-09');
    });

    test('MER-11: a task after an unknown id is reported', () {
      expect(
        parseMermaid('gantt\nsection S\nT :after zz, 2d'),
        isA<MermaidInvalid>(),
      );
    });
  });

  group('parseMermaid state diagrams', () {
    test('MER-12: a composite state is a group with its own start and end; '
        'transitions into it reach its start; notes are note nodes', () {
      final d =
          parseMermaid('''
stateDiagram-v2
    [*] --> Draft
    Draft --> Review : submit
    state Review {
        [*] --> Reading
        Reading --> Commenting
        Commenting --> [*]
    }
    note right of Draft : editable
    state check <<choice>>
    Review --> check
    check --> [*]
''')
              as MermaidFlowchart;
      final group = d.subgraphs.single;
      expect(group.title, 'Review');
      expect(group.nodes, containsAll(['Reading', 'Commenting']));
      expect(d.nodes, isNot(contains('Review')), reason: 'the group alone');
      final note = d.nodes.values.singleWhere(
        (n) => n.shape == MermaidNodeShape.note,
      );
      expect(note.label, 'editable');
      expect(
        d.edges.any((e) => {e.from, e.to}.containsAll([note.id, 'Draft'])),
        isTrue,
      );
      expect(d.nodes['check']!.shape, MermaidNodeShape.diamond);
      // Draft --> Review goes to the composite's start point, inside it.
      final submit = d.edges.singleWhere((e) => e.label == 'submit');
      expect(d.nodes[submit.to]!.shape, MermaidNodeShape.point);
      expect(group.nodes, contains(submit.to));
    });
  });
}
