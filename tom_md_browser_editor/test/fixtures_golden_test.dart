// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The fixture documents as the component draws them, light and dark
/// (test/goldens/). What they show is held to the MD Browser page's
/// rendering by fixtures_page_equivalence_test.dart; these pin how. The
/// large SOM document is pinned at its top and at a revealed item far down.
///
/// Regenerate after a deliberate change of the look:
/// `flutter test --update-goldens test/fixtures_golden_test.dart`.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import 'support/fixtures.dart';

void main() {
  for (final name in fixtureNames()) {
    for (final (theme, look) in [
      (ThemeData.light(), 'light'),
      (ThemeData.dark(), 'dark'),
    ]) {
      final large = name == 'large_som_document';
      testWidgets('MDB-GOLD: $name ($look)', (tester) async {
        final c = browserController(
          text: fixtureText(name),
          team: fixtureTeam(name),
        );
        addTearDown(c.dispose);
        await pumpBrowser(
          tester,
          c,
          theme: theme,
          size: large
              ? const Size(900, 900)
              // The diagrams fixture draws every mermaid type and the math.
              : Size(900, name == 'diagrams_math' ? 3400 : 2600),
        );
        await expectLater(
          find.byType(MdBrowserView),
          matchesGoldenFile('goldens/${name}_$look.png'),
        );
        if (!large) return;
        final far = c.document.headings.firstWhere((h) => h.id == 'GOALS');
        c.reveal(far.target).ignore();
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MdBrowserView),
          matchesGoldenFile('goldens/${name}_revealed_$look.png'),
        );
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }
}
