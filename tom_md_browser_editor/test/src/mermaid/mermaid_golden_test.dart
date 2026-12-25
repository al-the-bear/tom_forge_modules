// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Class, entity-relationship, gantt and composite state diagrams as the
/// component draws them (test/goldens/mermaid_*.png).
///
/// Regenerate after a deliberate change of the look:
/// `flutter test --update-goldens test/src/mermaid/mermaid_golden_test.dart`.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _diagrams = {
  'class': '''
classDiagram
    class Animal {
        <<abstract>>
        +String name
        +move(int distance) void
    }
    Animal <|-- Dog
    Animal <|-- Cat
    Dog "1" *-- "4" Leg : has
    Owner o-- Dog
    Dog ..> Food
    Dog : +bark() void
''',
  'er': '''
erDiagram
    CUSTOMER ||--o{ ORDER : places
    ORDER ||--|{ LINE_ITEM : contains
    CUSTOMER }|..|| ADDRESS : uses
    CUSTOMER {
        string id PK
        string name
    }
    ORDER {
        int number PK
        string customer FK
    }
''',
  'gantt': '''
gantt
    title A plan
    dateFormat YYYY-MM-DD
    section One
    Task :done, a1, 2026-01-01, 3d
    Next :active, a2, after a1, 4d
    section Two
    Check :crit, 2026-01-05, 2d
    Release :milestone, 2026-01-09, 0d
''',
  'state': '''
stateDiagram-v2
    [*] --> Draft
    Draft --> Review : submit
    state Review {
        [*] --> Reading
        Reading --> Commenting
        Commenting --> [*]
    }
    note right of Draft : editable
    Review --> [*]
''',
};

void main() {
  for (final MapEntry(key: name, value: source) in _diagrams.entries) {
    testWidgets('MER-GOLD: $name', (tester) async {
      final c = browserController(text: '```mermaid\n$source```\n');
      addTearDown(c.dispose);
      await pumpBrowser(tester, c, size: const Size(800, 700));
      await expectLater(
        find.byType(MdBrowserView),
        matchesGoldenFile('../../goldens/mermaid_$name.png'),
      );
    });
  }
}
