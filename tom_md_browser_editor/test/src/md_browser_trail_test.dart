// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Debug mode (tom_ai/modules_forge/_agent_guidelines/debug_mode.md): off by
/// default; on, the view writes its trail (`[MB …]`), beats once a second
/// and routes Flutter errors to the trail, and puts the host's handler back
/// when it goes.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../support/fixtures.dart';

void main() {
  test('TRL-1: the switch is off by default', () {
    expect(kMdBrowserDebug, isFalse);
  });

  testWidgets('TRL-2: on, the trail records the view\'s events, beats, routes '
      'Flutter errors and restores the handler', (tester) async {
    final printed = <String>[];
    final print = debugPrint;
    debugPrint = (m, {wrapWidth}) => printed.add(m ?? '');
    kMdBrowserDebug = true;
    addTearDown(() => kMdBrowserDebug = false);
    final host = FlutterError.onError;
    final c = browserController(text: '# A\n\n## B\n');
    addTearDown(c.dispose);
    await pumpBrowser(tester, c);
    expect(FlutterError.onError, isNot(same(host)));
    final revealed = c.reveal(c.document.headings.last.target);
    await tester.pumpAndSettle();
    expect(await revealed, isTrue);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpWidget(const SizedBox());
    // Flutter's debug variables are back before the test ends.
    debugPrint = print;
    expect(FlutterError.onError, same(host));
    final trail = printed.where((l) => l.startsWith('[MB ')).join('\n');
    expect(trail, contains('view attached'));
    expect(trail, contains('document: 2 blocks, 2 headings'));
    expect(trail, contains('reveal MdBrowserTarget(heading, line 2)'));
    expect(trail, contains('heartbeat'));
    expect(trail, contains('view detached'));
  });
}
