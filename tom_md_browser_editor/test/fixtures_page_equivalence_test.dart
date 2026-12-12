// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The component shows what the VS Code extension's MD Browser page shows
/// (D39 §2.3): for every fixture document, what it rendered — headings,
/// inline marks by kind, questions open and answered, comment paragraphs,
/// conflict blocks, proposed answers, team-review chips by name, mermaid
/// diagrams, code blocks, tables, links, task items — is what the page
/// rendered (`<name>.page.json`, written by tool/md_browser_page_summary.cjs
/// from the page's own scripts).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import 'support/fixtures.dart';

void main() {
  for (final name in fixtureNames()) {
    testWidgets('MDB-EQ: $name renders what the MD Browser page renders', (
      tester,
    ) async {
      final log = MdRenderLog();
      final controller = browserController(
        text: fixtureText(name),
        path: '/fixtures/$name.md',
        team: fixtureTeam(name),
      );
      addTearDown(controller.dispose);
      await pumpBrowser(tester, controller, log: log);
      final mine = renderSummary(log);
      final page = pageSummary(name);
      for (final key in page.keys) {
        expect(mine[key], page[key], reason: '$name: $key');
      }
    });
  }
}
