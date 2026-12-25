// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The MD Browser component with an outline and a review-item list beside
/// the document, both driving its navigation API: a tap reveals the heading
/// or item, the outline marks the heading being read, both lists are made
/// again when the document changes. The documents are the example's assets;
/// their links, back and forward work between them.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecReviewAnnotation;

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (arguments.contains('--trail=mdbrowser')) kMdBrowserDebug = true;
  await installExampleTexts();
  runApp(MdBrowserExampleApp(controller: await openExample()));
}

/// The folder of the example's documents.
const kExampleDocs = 'assets/docs';

/// Installs the texts `buildkit :tom-resources` assembled for the example.
Future<void> installExampleTexts() async {
  final json = await rootBundle.loadString(
    'assets/resources/tom_md_browser_editor_example_en.json',
  );
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(json) as Map<String, dynamic>),
  );
}

/// The example's documents, copied from its assets into a memory store, so
/// they can be edited (the copy lives as long as the app).
const kExampleFiles = [
  'index.md',
  'review_notation.md',
  'review_edits.md',
  'team_round_merged.md',
  'diagrams_math.md',
  'commonmark_gfm.md',
];

/// A controller over the example's documents, at `index.md`, editable,
/// signing as `alice`, made in the scope the example mounts the component's
/// texts at.
Future<MdBrowserController> openExample() async {
  final team = await rootBundle.loadString(
    '$kExampleDocs/team_round_merged.team.json',
  );
  final store = MdBrowserMemoryStore({
    for (final f in kExampleFiles)
      '/$kExampleDocs/$f': await rootBundle.loadString('$kExampleDocs/$f'),
  });
  return TomScope.withScope(
    'tom_md_browser_editor',
    () => MdBrowserController(
      path: '/$kExampleDocs/index.md',
      store: store,
      author: 'alice',
      team: MdBrowserReviewTeam([
        for (final m in jsonDecode(team) as List)
          MdBrowserMember(
            m['memberId'] as String,
            displayName: m['displayName'] as String?,
            role: m['role'] as String?,
            guest: m['guest'] == true,
          ),
      ]),
    ),
  );
}

/// The app: outline, document, review items.
class MdBrowserExampleApp extends StatelessWidget {
  /// The app over [controller].
  const MdBrowserExampleApp({super.key, required this.controller});

  /// The browser.
  final MdBrowserController controller;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MD Browser',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: MdBrowserExamplePage(controller: controller),
  );
}

/// The page: the three panes side by side on a wide screen; the lists in a
/// drawer and an end drawer on a narrow one.
class MdBrowserExamplePage extends StatefulWidget {
  /// The page over [controller].
  const MdBrowserExamplePage({super.key, required this.controller});

  /// The browser.
  final MdBrowserController controller;

  @override
  State<MdBrowserExamplePage> createState() => _MdBrowserExamplePageState();
}

class _MdBrowserExamplePageState extends State<MdBrowserExamplePage> {
  late final StreamSubscription<MdBrowserDocument> _changes;
  var _items = <(MdBrowserTarget, String)>[];

  MdBrowserController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _changes = _c.changed.listen((_) => setState(_listItems));
    _listItems();
    if (_c.path != null && _c.text.isEmpty) unawaited(_c.reload());
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  /// The review items, computed from the text through the runtime.
  void _listItems() {
    final annotations = mdBrowserAnnotations(_c.text);
    final targets = MdBrowserTarget.forAnnotations(annotations);
    _items = [
      for (var i = 0; i < annotations.length; i++)
        (targets[i], _describe(annotations[i])),
    ];
  }

  static String _describe(SpecReviewAnnotation a) =>
      [?a.id, (a.topic ?? a.text).split('\n').first].join(' — ');

  void _reveal(MdBrowserTarget target, BuildContext context) {
    unawaited(_c.reveal(target));
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold?.isDrawerOpen ?? false) scaffold!.closeDrawer();
    if (scaffold?.isEndDrawerOpen ?? false) scaffold!.closeEndDrawer();
  }

  Widget _outline() => ValueListenableBuilder<MdBrowserHeading?>(
    valueListenable: _c.readingPosition,
    builder: (context, reading, _) => ListView(
      key: const ValueKey('example-outline'),
      children: [
        for (final h in _c.document.headings)
          ListTile(
            key: ValueKey('outline-${h.line}'),
            dense: true,
            selected: h == reading,
            contentPadding: EdgeInsets.only(
              left: 8.0 + 12 * ((h.level - 1).clamp(0, 6)),
              right: 8,
            ),
            title: Text(h.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => _reveal(h.target, context),
          ),
      ],
    ),
  );

  Widget _itemList() => ValueListenableBuilder<MdBrowserTarget?>(
    valueListenable: _c.revealed,
    builder: (context, revealed, _) => ListView(
      key: const ValueKey('example-items'),
      children: [
        for (final (target, label) in _items)
          ListTile(
            key: ValueKey(
              'item-${target.kind.name}-${target.line}-${target.index}',
            ),
            dense: true,
            selected: target == revealed,
            leading: Icon(switch (target.kind) {
              MdBrowserItemKind.question => Icons.help_outline,
              MdBrowserItemKind.comment => Icons.comment_outlined,
              MdBrowserItemKind.mark => Icons.edit_note,
              MdBrowserItemKind.conflict => Icons.call_split,
              MdBrowserItemKind.heading => Icons.title,
            }),
            title: Text(
              label.isEmpty ? target.kind.name : label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _reveal(target, context),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 1000;
        // The team review's legend, filter, counter and Next unresolved
        // above the document.
        final browser = Column(
          children: [
            MdTeamReviewBar(controller: _c),
            Expanded(child: MdBrowserView(controller: _c)),
          ],
        );
        return Scaffold(
          appBar: AppBar(
            title: Text(_c.document.headings.firstOrNull?.text ?? ''),
            actions: [MdBrowserToolbar(controller: _c)],
          ),
          drawer: wide ? null : Drawer(child: _outline()),
          endDrawer: wide ? null : Drawer(child: _itemList()),
          body: wide
              ? Row(
                  children: [
                    SizedBox(width: 260, child: _outline()),
                    const VerticalDivider(width: 1),
                    Expanded(child: browser),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 300, child: _itemList()),
                  ],
                )
              : browser,
        );
      },
    ),
  );
}
