// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The fixture documents and how the tests show them: the view in the
/// package's text scope, with a fixture's review team.
///
/// A fixture is `<name>.md` in test/fixtures/md_browser, or a document of
/// the MD Browser page's shared fixture set (the VS Code extension's
/// `conformance/md_browser/documents/`, which every host of the page runs)
/// named in `shared_documents.json` there. What only this component needs
/// stays in its own folder: the page summaries (`<name>.page.json`) and the
/// review teams (`<name>.team.json`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

/// The fixture folder.
const fixtureDir = 'test/fixtures/md_browser';

/// The fixtures read from the shared set: name → the document's path from
/// the package root (`shared_documents.json`).
final Map<String, String> sharedFixtures = () {
  final index =
      jsonDecode(File('$fixtureDir/shared_documents.json').readAsStringSync())
          as Map<String, Object?>;
  final folder = '$fixtureDir/${index['sharedDocuments']}';
  return {
    for (final MapEntry(:key, :value)
        in (index['documents'] as Map<String, Object?>).entries)
      key: '$folder/$value',
  };
}();

/// The fixture documents' names (without `.md`), sorted: the component's
/// own and the shared ones.
List<String> fixtureNames() => {
  ...Directory(fixtureDir)
      .listSync()
      .whereType<File>()
      .map((f) => f.uri.pathSegments.last)
      .where((n) => n.endsWith('.md'))
      .map((n) => n.substring(0, n.length - 3)),
  ...sharedFixtures.keys,
}.toList()..sort();

/// The file of fixture [name]: the shared set's document, else the
/// component's own.
File fixtureFile(String name) {
  final shared = sharedFixtures[name];
  if (shared == null) return File('$fixtureDir/$name.md');
  final file = File(shared);
  if (!file.existsSync()) {
    throw StateError(
      'fixture $name is the MD Browser page\'s shared document $shared, '
      'which is not there: clone tom_ai/vscode beside tom_ai/modules_forge',
    );
  }
  return file;
}

/// The text of fixture [name].
String fixtureText(String name) => fixtureFile(name).readAsStringSync();

/// The review team of fixture [name], or null.
MdBrowserReviewTeam? fixtureTeam(String name) {
  final f = File('$fixtureDir/$name.team.json');
  if (!f.existsSync()) return null;
  return MdBrowserReviewTeam([
    for (final m in jsonDecode(f.readAsStringSync()) as List)
      MdBrowserMember(
        m['memberId'] as String,
        displayName: m['displayName'] as String?,
        role: m['role'] as String?,
        guest: m['guest'] == true,
      ),
  ]);
}

/// What the MD Browser page shows of fixture [name]
/// (tool/md_browser_page_summary.cjs).
Map<String, Object?> pageSummary(String name) =>
    jsonDecode(File('$fixtureDir/$name.page.json').readAsStringSync())
        as Map<String, Object?>;

/// A controller made in the package's text scope, as an application
/// constructs the component under the scope it mounts the package at.
MdBrowserController browserController({
  String text = '',
  String? path,
  MdBrowserLoader? loader,
  MdBrowserLinkHandler? onLink,
  MdBrowserReviewTeam? team,
  bool liveMode = false,
  MdBrowserStore? store,
  String? author,
  String Function()? clock,
  bool readOnly = false,
  bool reviewing = false,
  MdBrowserTrackingMemory? trackingMemory,
}) => TomScope.withScope(
  'tom_md_browser_editor',
  () => MdBrowserController(
    text: text,
    path: path,
    loader: loader,
    onLink: onLink,
    team: team,
    liveMode: liveMode,
    store: store,
    author: author,
    clock: clock,
    readOnly: readOnly,
    reviewing: reviewing,
    trackingMemory: trackingMemory,
  ),
);

/// Shows [controller] in a view of [size] under the package's text scope.
Future<GlobalKey<MdBrowserViewState>> pumpBrowser(
  WidgetTester tester,
  MdBrowserController controller, {
  Size size = const Size(900, 700),
  MdRenderLog? log,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<MdBrowserViewState>();
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? ThemeData.light(),
      home: Scaffold(
        body: MdBrowserView(
          key: key,
          controller: controller,
          debugRenderLog: log,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

/// The same account as the page's, from what the view rendered.
Map<String, Object?> renderSummary(MdRenderLog log) {
  final e = log.entries;
  Iterable<List<Object?>> of(String kind) => e.where((x) => x.first == kind);
  final questions = of('question').toList();
  return {
    'headings': [
      for (final h in of('heading')) [h[1], h[2]],
    ],
    'headingIds': [
      for (final h in of('heading'))
        if (h[3] != null) h[3],
    ],
    'marks': [for (final m in of('mark')) m[1]],
    'questions': questions.length,
    'openQuestions': questions.where((q) => q[4] == null).length,
    'comments': [for (final c in of('comment')) c[1]],
    'conflicts': of('conflict').length,
    'proposals': questions.where((q) => q[5] != null).length,
    'chips': [for (final c in of('chip')) c[1]]..sort(),
    'mermaid': of('mermaid').length,
    'code': of('code').length,
    'tables': of('table').length,
    'links': [for (final l in of('link')) l[1]],
    'tasks': of('task').length,
  };
}
