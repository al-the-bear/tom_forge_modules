// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

void main() {
  group('MdBrowserLinkResolver', () {
    final r = MdBrowserLinkResolver(root: '/ws');

    test('LR-1: what each kind of link does', () {
      MdBrowserLink at(String href) => r.resolve(href, from: '/ws/docs/a.md');
      expect(at('https://x.org/p').action, MdLinkAction.openExternal);
      expect(at('mailto:a@b.c').action, MdLinkAction.openExternal);
      expect(at('#part-2').anchor, 'part-2');
      expect(at('#part-2').action, MdLinkAction.scrollToAnchor);
      final doc = at('../b/c.md#sec');
      expect(
        (doc.action, doc.path, doc.anchor),
        (MdLinkAction.openDocument, '/ws/b/c.md', 'sec'),
      );
      final code = at('lib/x.dart#L20');
      expect(
        (code.action, code.path, code.line),
        (MdLinkAction.openOther, '/ws/docs/lib/x.dart', 20),
      );
      expect(at('issue:42').reference, 'issue:42');
      expect(at('Read%20me.md').path, '/ws/docs/Read me.md');
      expect(at('  ').action, MdLinkAction.error);
    });

    test('LR-2: a relative link of a document without a path resolves '
        'against the root, else leads nowhere', () {
      expect(r.resolve('a.md').path, '/ws/a.md');
      expect(
        MdBrowserLinkResolver().resolve('a.md').action,
        MdLinkAction.error,
      );
      final win = MdBrowserLinkResolver(pathContext: p.windows);
      expect(
        win.resolve(r'..\b.md', from: r'C:\ws\docs\a.md').path,
        r'C:\ws\b.md',
      );
    });
  });

  group('MdBrowserHistory', () {
    test('HIS-1: back and forward move through the entries; a new one drops '
        'those after the current; the oldest go past the maximum', () {
      final h = MdBrowserHistory(maxEntries: 3);
      for (final f in ['a', 'b', 'c']) {
        h.push(MdBrowserHistoryEntry(f));
      }
      expect(h.canGoForward, isFalse);
      expect(h.goBack()!.path, 'b');
      h.push(MdBrowserHistoryEntry('d'));
      expect(h.canGoForward, isFalse);
      h.push(MdBrowserHistoryEntry('e'));
      expect(h.goBack()!.path, 'd');
      expect(h.goBack()!.path, 'b');
      expect(h.canGoBack, isFalse);
      expect(h.goForward()!.path, 'd');
    });
  });
}
