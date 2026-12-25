// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A search hit's text highlighted: the terms the search matched are drawn
/// on the search-hit background wherever they occur in the section of the
/// hit, and nowhere else.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../../support/fixtures.dart';

const _doc = '''# Orders

The order is captured.

## Capture

An order is captured from EDI and the order number kept.

## Billing

The order is billed.
''';

/// The texts the view drew on [background].
List<String> _drawnOn(WidgetTester tester, Color background) {
  final out = <String>[];
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    rich.text.visitChildren((span) {
      if (span is TextSpan &&
          span.text != null &&
          span.style?.backgroundColor == background) {
        out.add(span.text!);
      }
      return true;
    });
  }
  return out;
}

void main() {
  group('MdSearchHighlight', () {
    test('SH-1: finds every occurrence, ignoring case unless asked, merged '
        'where terms overlap', () {
      const h = MdSearchHighlight(['order', 'der n']);
      expect(h.rangesIn('Order: the order number'), [(0, 5), (11, 18)]);
      const exact = MdSearchHighlight(['order'], caseSensitive: true);
      expect(exact.rangesIn('Order: the order'), [(11, 16)]);
      expect(const MdSearchHighlight(['']).rangesIn('text'), isEmpty);
    });

    test('SH-2: covers its lines, to the end when open', () {
      const h = MdSearchHighlight(['x'], fromLine: 4, toLine: 8);
      expect(
        [h.coversLine(3), h.coversLine(4), h.coversLine(8)],
        [false, true, false],
      );
      expect(const MdSearchHighlight(['x'], fromLine: 2).coversLine(99), true);
    });
  });

  testWidgets('SH-3: a hit in a section highlights its terms there only, and '
      'clearing it removes them', (tester) async {
    final c = browserController(text: _doc);
    addTearDown(c.dispose);
    final log = MdRenderLog();
    await pumpBrowser(tester, c, log: log);
    final background = MdBrowserStyle.of(
      ThemeData.light().colorScheme,
    ).searchHitBackground;

    final capture = c.document.headings.firstWhere((h) => h.text == 'Capture');
    c.highlightSection(capture.line, ['order']);
    await tester.pumpAndSettle();
    expect(c.searchHighlight!.fromLine, capture.line);
    expect(
      c.searchHighlight!.toLine,
      c.document.headings.firstWhere((h) => h.text == 'Billing').line,
    );
    // The Capture section's two occurrences, not the others'.
    expect(_drawnOn(tester, background), ['order', 'order']);
    expect(log.entries.where((e) => e.first == 'searchHit').map((e) => e[1]), [
      'order',
      'order',
    ]);

    c.searchHighlight = null;
    await tester.pumpAndSettle();
    expect(_drawnOn(tester, background), isEmpty);
  });
}
