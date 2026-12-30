// Section references: tom_website_editor_specification.md

// WebsiteContentBrowser (§6a): the catalog tree + field/page detail pane. The
// view holds no catalog state; it renders the [WebsiteContentController] and
// drives the pin action on tap. These widget tests cover the disabled state,
// the record tree, managed-vs-editable field rendering, the pin affordance, and
// the typed-suffix inline-editor routing.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomTextField;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeTextScope, TomAuthState;
import 'package:tom_website_editor/tom_website_editor.dart';

const _config = '''
version: 1
websites:
  - id: alpha
    label: Alpha
    paths:
      websiteRoot: "/sites/a"
    content:
      dir: "{websiteRoot}/content"
      # This suite exercises the typed-suffix inline editor on the `summary-md`
      # record field, so it configures that suffixed field explicitly rather than
      # depending on the canonical default (which lists the unsuffixed §7.4
      # copy-file front-matter keys `tagline`/`summary`/`enables`; forge web todo 14).
      editableFields: [tagline, summary-md]
  - id: beta
    paths:
      websiteRoot: "/sites/b"
''';

const _button = '''
id: button
name: Button
tagline: A clickable thing
summary-md: "## Button"
status: stable
''';

// A component carrying a `_generated` provenance block, a pinned field, and a
// managed field whose value contains a §3 placeholder — used by the step-10
// provenance/placeholder-hint tests.
// Kept short so every field row fits the default 800x600 test viewport (the
// detail pane is a lazy ListView — off-screen rows are not built).
const _buttonGen = '''
name: Button
status: stable
version: "1.0.0"  # @manual
docsUrl: "{websiteRoot}/docs/button"
_generated:
  by: tom-generate
  at: 2026-06-01T10:00:00Z
''';

// Two components with modules, used by the tree-pruning (2a) and attribute
// search (2b) tests. Each module carries a managed `color` field so the
// attribute search has cross-module hits to aggregate.
const _buttonTree = '''
id: button
name: Button
modules:
  - id: primary
    name: Primary
    color: blue
  - id: secondary
    name: Secondary
    color: gray
''';

const _cardTree = '''
id: card
name: Card
modules:
  - id: header
    name: Header
    color: white
''';

// A component carrying the §9 item-1 `groups:` block: four modules, two of which
// are grouped under "Primary actions", one under "Helpers", leaving `badge`
// ungrouped (it falls under "Other modules"). Used by the groups-editor tests.
const _buttonGroups = '''
id: button
name: Button
groups:
  - label: Primary actions
    members: [primary, secondary]
  - label: Helpers
    members: [icon]
modules:
  - id: primary
    name: Primary
  - id: secondary
    name: Secondary
  - id: icon
    name: Icon
  - id: badge
    name: Badge
''';

// As above but one group lists a stale member id (`ghost`) that resolves to no
// module — used to exercise the unknown-member warning.
const _buttonGroupsStale = '''
id: button
name: Button
groups:
  - label: Primary actions
    members: [primary, ghost]
modules:
  - id: primary
    name: Primary
  - id: secondary
    name: Secondary
''';

class _FakeContentFs implements WebsiteContentFs {
  _FakeContentFs(this.files);
  final Map<Uri, String> files;
  final List<({Uri uri, String content})> writes = [];

  @override
  Future<List<Uri>> listFiles(Uri directory) async {
    final prefix = directory.path.endsWith('/')
        ? directory.path
        : '${directory.path}/';
    return [
      for (final uri in files.keys)
        if (uri.path.startsWith(prefix) &&
            !uri.path.substring(prefix.length).contains('/'))
          uri,
    ];
  }

  @override
  Future<List<ContentFsEntry>> listEntries(Uri directory) async => [
        for (final uri in await listFiles(directory))
          ContentFsEntry(uri: uri, isDirectory: false),
      ];

  @override
  Future<String> read(Uri uri) async => files[uri]!;

  @override
  Future<void> write(Uri uri, String content) async {
    files[uri] = content;
    writes.add((uri: uri, content: content));
  }

  @override
  Future<bool> exists(Uri uri) async {
    if (files.containsKey(uri)) return true;
    final prefix = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return files.keys.any((u) => u.path.startsWith(prefix));
  }

  @override
  Future<void> delete(Uri uri) async {
    files.remove(uri);
    final prefix = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    files.removeWhere((u, _) => u.path.startsWith(prefix));
  }

  @override
  Future<void> rename(Uri from, Uri to) async {
    final content = files.remove(from);
    if (content != null) files[to] = content;
  }
}

Future<(WebsiteContentController, _FakeContentFs)> _loaded({
  String? activeId,
}) async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  if (activeId != null) editor.selectWebsite(activeId);
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _button,
    Uri.file('/sites/a/content/site.yaml'): 'title: Alpha\n',
    Uri.file('/sites/a/content/pages/home.md'): '# Home\n',
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

Future<(WebsiteContentController, _FakeContentFs)> _loadedGen() async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _buttonGen,
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

Future<(WebsiteContentController, _FakeContentFs)> _loadedTree() async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _buttonTree,
    Uri.file('/sites/a/content/components/card.yaml'): _cardTree,
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

Future<(WebsiteContentController, _FakeContentFs)> _loadedGroups(
    String component) async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): component,
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

Future<(WebsiteContentController, _FakeContentFs)> _loadedSiteCopy() async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _button,
    Uri.file('/sites/a/content/site.yaml'): 'title: Alpha\n',
    Uri.file('/sites/a/content/copy/home.md'): '# Home\n',
    Uri.file('/sites/a/content/copy/news.md'): '# News\n',
    // A per-entity copy file is loaded but is NOT site-level copy.
    Uri.file('/sites/a/content/copy/button_component.md'): '# Button\n',
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

/// Loads a website whose `content/copy/` holds the full §7.4 copy spread: the
/// site-level files, per-entity component/module/submodule/area copy, and one
/// non-convention ("loose") file — so the enumeration tests can prove that
/// every copy file reaches the §6a tree (none is silently dropped).
Future<(WebsiteContentController, _FakeContentFs)> _loadedAllCopy() async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _button,
    Uri.file('/sites/a/content/site.yaml'): 'title: Alpha\n',
    Uri.file('/sites/a/content/copy/home.md'): '# Home\n',
    Uri.file('/sites/a/content/copy/news.md'): '# News\n',
    Uri.file('/sites/a/content/copy/button_component.md'): '# Button\n',
    Uri.file('/sites/a/content/copy/auth_login_module.md'): '# Login\n',
    Uri.file('/sites/a/content/copy/auth_login_basic_submodule.md'): '# Basic\n',
    Uri.file('/sites/a/content/copy/marketing_area.md'): '# Marketing\n',
    // A non-convention name: must still surface (never dropped).
    Uri.file('/sites/a/content/copy/orphan.md'): '# Orphan\n',
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

/// A standalone page with `title` / `route` front-matter above a region-aware
/// body (§9 item 3) — the `impressum.md` case the spec calls out.
const _impressum = '''
---
title: Impressum
route: /impressum
---
<!-- @tom:override -->
# Impressum

Hand-authored legal text.

<!-- @tom:managed -->
Generated footer.
''';

Future<(WebsiteContentController, _FakeContentFs)> _loadedPage() async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _button,
    Uri.file('/sites/a/content/site.yaml'): 'title: Alpha\n',
    Uri.file('/sites/a/content/pages/impressum.md'): _impressum,
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

/// A site.yaml whose home page ships with no featured component: `home.featured:`
/// is present but blank, so the components page renders the flat grid (§9 item 4).
const _siteBlankFeatured = '''
title: Alpha Site
tagline-md: A demo site.
home:
  featured:
''';

/// Loads the browser with two real components (button, card) and a [site]
/// config, so the §6a site pane can offer them as featured-component targets.
Future<(WebsiteContentController, _FakeContentFs)> _loadedSiteConfig({
  String site = _siteBlankFeatured,
}) async {
  final editor = WebsiteEditorController(configReader: () async => _config);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/button.yaml'): _button,
    Uri.file('/sites/a/content/components/card.yaml'): _cardTree,
    Uri.file('/sites/a/content/site.yaml'): site,
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

// A config whose website declares a `sourceRoot` path (§9 item 5): the base the
// repo-sourced README/LICENSE/release docs resolve against.
const _configWithSource = '''
version: 1
websites:
  - id: alpha
    label: Alpha
    paths:
      websiteRoot: "/sites/a"
      sourceRoot: "/src"
    content:
      dir: "{websiteRoot}/content"
''';

// A component whose module `Primary` has a repo root (`path:`) carrying all
// three repo docs — the QA case for §9 item 5.
const _widgetsRepoDocs = '''
_generated:
  source: pkg/widgets
  generator: gen.dart
id: widgets
name: Widgets
modules:
  - id: primary
    name: Primary
    path: pkg/widgets/primary
''';

/// Loads the browser with a component whose `Primary` module's repo root holds
/// a README, a LICENSE, and a release.md (§9 item 5).
Future<(WebsiteContentController, _FakeContentFs)> _loadedRepoDocs() async {
  final editor =
      WebsiteEditorController(configReader: () async => _configWithSource);
  await editor.load();
  final fs = _FakeContentFs({
    Uri.file('/sites/a/content/components/widgets.yaml'): _widgetsRepoDocs,
    Uri.file('/src/pkg/widgets/primary/README.md'): '# Primary',
    Uri.file('/src/pkg/widgets/primary/LICENSE'): 'BSD-3-Clause',
    Uri.file('/src/pkg/widgets/primary/release.md'): '# 1.0.0',
  });
  final controller =
      WebsiteContentController(editor: editor, fileSystem: fs);
  await controller.refresh();
  return (controller, fs);
}

Future<void> _pump(WidgetTester tester, WebsiteContentBrowser view) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: Builder(builder: view.buildMain)),
  ));
  await tester.pumpAndSettle();
}

/// Pumps the browser in a tall viewport so the lazily-built detail-pane
/// ListView materializes the whole groups editor (the section sits below the
/// component's fields and would otherwise be off-screen at the default 600px).
Future<void> _pumpTall(WidgetTester tester, WebsiteContentBrowser view) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: Builder(builder: view.buildMain)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('TWE-BROWSE-01: disabled without a content block',
      (tester) async {
    final (controller, _) = await _loaded(activeId: 'beta');
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    expect(find.textContaining('no "content:" block'), findsOneWidget);
  });

  testWidgets('TWE-BROWSE-SEARCH: the filter and the two attribute search '
      'boxes are hint-only TomTextFields: their hints, no label',
      (tester) async {
    final (controller, _) = await _loaded();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    for (final (tomId, hint) in const [
      ('content.filterSearchField', 'Filter by name'),
      ('content.attributeNameSearchField', 'Search attribute names'),
      ('content.attributeValueSearchField', 'Search attribute values'),
    ]) {
      final field = find.byWidgetPredicate(
        (widget) => widget is TomTextField && widget.tomId == tomId,
      );
      expect(field, findsOneWidget, reason: tomId);
      final decoration = tester
          .widget<TextField>(
            find.descendant(of: field, matching: find.byType(TextField)),
          )
          .decoration!;
      expect(decoration.hintText, hint, reason: tomId);
      expect(decoration.labelText, isNull, reason: tomId);
      expect(decoration.label, isNull, reason: tomId);
    }
  });

  testWidgets('TWE-BROWSE-02: renders the component tree', (tester) async {
    final (controller, _) = await _loaded();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    expect(find.text('Button'), findsOneWidget);
  });

  testWidgets('TWE-BROWSE-03: managed field shows a pin button, editable does not',
      (tester) async {
    final (controller, _) = await _loaded();
    final view = WebsiteContentBrowser(controller: controller);
    await _pump(tester, view);

    // Select the component record.
    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    // Managed field "status" has a Pin affordance; editable "tagline" does not.
    expect(find.text('status'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Pin'), findsWidgets);
    expect(find.text('tagline'), findsOneWidget);
  });

  testWidgets('TWE-BROWSE-04: pin button writes the pin to disk',
      (tester) async {
    final (controller, fs) = await _loaded();
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    final view = WebsiteContentBrowser(controller: controller);
    await _pump(tester, view);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Pin').first);
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('# @manual'));
  });

  testWidgets('TWE-BROWSE-05: editable fields route to typed inline editors',
      (tester) async {
    final (controller, _) = await _loaded();
    final view = WebsiteContentBrowser(controller: controller);
    await _pump(tester, view);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    // tagline → plain text; summary-md → Markdown helper label.
    expect(find.text('Markdown'), findsOneWidget);
    expect(find.byKey(const ValueKey('content-field-tagline')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('content-field-summary-md')),
        findsOneWidget);
  });

  testWidgets(
      'TWE-BROWSE-06: tapping a record/page/site opens its backing file',
      (tester) async {
    final (controller, _) = await _loaded();
    final opened = <Uri>[];
    final view = WebsiteContentBrowser(
      controller: controller,
      onOpenFile: opened.add,
    );
    await _pump(tester, view);

    // A component record opens content/components/<c>.yaml.
    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();
    // site.yaml opens itself; a page opens content/pages/<p>.md.
    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('home.md'));
    await tester.pumpAndSettle();

    expect(opened, [
      Uri.file('/sites/a/content/components/button.yaml'),
      Uri.file('/sites/a/content/site.yaml'),
      Uri.file('/sites/a/content/pages/home.md'),
    ]);
  });

  testWidgets('TWE-BROWSE-07: detail pane Open-in-editor reopens the file',
      (tester) async {
    final (controller, _) = await _loaded();
    final opened = <Uri>[];
    final view = WebsiteContentBrowser(
      controller: controller,
      onOpenFile: opened.add,
    );
    await _pump(tester, view);

    // Select site.yaml (tap opens once), then use the detail-pane button.
    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();
    // The button sits at the bottom of the (scrollable) site pane, below the
    // detailed-components editor, so scroll it into view before tapping.
    final openButton = find.widgetWithText(FilledButton, 'Open in editor');
    await tester.dragUntilVisible(
      openButton,
      find.byKey(const ValueKey('site-detailed-components')),
      const Offset(0, -100),
    );
    await tester.tap(openButton);
    await tester.pumpAndSettle();

    expect(opened, [
      Uri.file('/sites/a/content/site.yaml'),
      Uri.file('/sites/a/content/site.yaml'),
    ]);
  });

  testWidgets('TWE-BROWSE-08: editing a scalar field persists on submit',
      (tester) async {
    final (controller, fs) = await _loaded();
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    final view = WebsiteContentBrowser(controller: controller);
    await _pump(tester, view);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('content-field-tagline')), 'Pressable');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('tagline: Pressable'));
    // The edit round-trips: re-parsing keeps the rest of the document intact.
    expect(fs.files[uri], contains('id: button'));
    expect(fs.files[uri], contains('summary-md:'));
  });

  testWidgets('TWE-BROWSE-09: a managed field has no inline editor',
      (tester) async {
    final (controller, _) = await _loaded();
    final view = WebsiteContentBrowser(controller: controller);
    await _pump(tester, view);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    // The managed "status" field renders read-only (a Pin affordance), never an
    // editable text field keyed for it.
    expect(find.text('status'), findsOneWidget);
    expect(find.byKey(const ValueKey('content-field-status')), findsNothing);
  });

  testWidgets('TWE-BROWSE-10: an -md field routes to the full editor, not inline',
      (tester) async {
    final (controller, _) = await _loaded();
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    final opened = <Uri>[];
    final view = WebsiteContentBrowser(
      controller: controller,
      onOpenFile: opened.add,
    );
    await _pump(tester, view);

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();
    opened.clear(); // ignore the open triggered by selecting the record

    // The -md field is not an inline TextField; it offers an open-in-editor
    // affordance that routes the backing file to the full editor.
    final mdField = find.byKey(const ValueKey('content-field-summary-md'));
    expect(
        find.descendant(of: mdField, matching: find.byType(TextField)),
        findsNothing);
    await tester.tap(find.descendant(
        of: mdField, matching: find.byType(OutlinedButton)));
    await tester.pumpAndSettle();

    expect(opened, [uri]);
  });

  // TWE-BROWSE-11: the §9 search box narrows the visible catalog to matches.
  testWidgets('TWE-BROWSE-11: the filter narrows the visible nodes',
      (tester) async {
    final (controller, _) = await _loaded();
    await _pump(tester, WebsiteContentBrowser(controller: controller));
    expect(find.text('Button'), findsOneWidget);
    expect(find.text('home.md'), findsOneWidget);
    expect(find.text('site.yaml'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('tree-filter')), 'home');
    await tester.pumpAndSettle();

    expect(find.text('home.md'), findsOneWidget);
    expect(find.text('Button'), findsNothing);
    expect(find.text('site.yaml'), findsNothing);
  });

  // TWE-BROWSE-12: a managed field surfaces the record's `_generated`
  // provenance as a badge whose tooltip names the generator.
  testWidgets('TWE-BROWSE-12: managed field renders a provenance badge',
      (tester) async {
    final (controller, _) = await _loadedGen();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    final badge = find.byKey(const ValueKey('provenance-status'));
    expect(badge, findsOneWidget);
    final tooltip = tester.widget<Tooltip>(
        find.ancestor(of: badge, matching: find.byType(Tooltip)));
    expect(tooltip.message, contains('tom-generate'));
  });

  // TWE-BROWSE-13: a value containing a §3 placeholder is visually
  // distinguished with a "resolves at generate time" hint.
  testWidgets('TWE-BROWSE-13: a placeholder value renders a generate-time hint',
      (tester) async {
    final (controller, _) = await _loadedGen();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    final hint = find.byKey(const ValueKey('placeholder-hint-docsUrl'));
    expect(hint, findsOneWidget);
    expect(
        find.descendant(
            of: hint, matching: find.textContaining('resolves at generate time')),
        findsOneWidget);
  });

  // TWE-BROWSE-14: a pinned field's badge carries a pin-state tooltip.
  testWidgets('TWE-BROWSE-14: a pinned field badge carries a pin-state tooltip',
      (tester) async {
    final (controller, _) = await _loadedGen();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    final badge = find.byKey(const ValueKey('badge-version'));
    expect(badge, findsOneWidget);
    final tooltip = tester.widget<Tooltip>(
        find.ancestor(of: badge, matching: find.byType(Tooltip)));
    expect(tooltip.message!.toLowerCase(), contains('manual'));
  });

  // TWE-BROWSE-15: a pinned field shows an Unpin affordance that removes the
  // `# @manual` marker from disk; a managed field shows none.
  testWidgets('TWE-BROWSE-15: unpin button reverts a pinned field to managed',
      (tester) async {
    final (controller, fs) = await _loadedGen();
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    // The pinned `version` field has an Unpin button; the managed `status`
    // field has none (it offers Pin instead).
    final unpin = find.byKey(const ValueKey('unpin-version'));
    expect(unpin, findsOneWidget);
    expect(find.byKey(const ValueKey('unpin-status')), findsNothing);

    await tester.tap(unpin);
    await tester.pumpAndSettle();

    // The marker is gone from disk; the value itself is kept.
    expect(fs.files[uri], isNot(contains('# @manual')));
    expect(fs.files[uri], contains('version: "1.0.0"'));

    // After the re-parse the Unpin affordance is gone (field is managed again).
    expect(find.byKey(const ValueKey('unpin-version')), findsNothing);
  });

  // TWE-BROWSE-16: the tree filter prunes by record name (contains, case-
  // insensitive) — a matched module keeps its component ancestor but hides
  // sibling modules and non-matching components.
  testWidgets('TWE-BROWSE-16: tree filter prunes to matching modules',
      (tester) async {
    final (controller, _) = await _loadedTree();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    // Everything is visible before filtering.
    expect(find.text('Button'), findsOneWidget);
    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('Secondary'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
    expect(find.text('Header'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('tree-filter')), 'primary');
    await tester.pumpAndSettle();

    // Only Primary matches; its Button ancestor stays as a container, but the
    // sibling module and the other component are pruned.
    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('Button'), findsOneWidget);
    expect(find.text('Secondary'), findsNothing);
    expect(find.text('Card'), findsNothing);
    expect(find.text('Header'), findsNothing);
  });

  // TWE-BROWSE-17: matching a component name reveals its full subtree.
  testWidgets('TWE-BROWSE-17: matching a component reveals its whole subtree',
      (tester) async {
    final (controller, _) = await _loadedTree();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.enterText(find.byKey(const ValueKey('tree-filter')), 'card');
    await tester.pumpAndSettle();

    // Card matches by name, so its Header module shows even though "header"
    // does not contain "card"; the Button subtree is pruned.
    expect(find.text('Card'), findsOneWidget);
    expect(find.text('Header'), findsOneWidget);
    expect(find.text('Button'), findsNothing);
    expect(find.text('Primary'), findsNothing);
  });

  // TWE-BROWSE-18: the attribute name search aggregates matching fields across
  // every visible module, each labelled with its record path.
  testWidgets('TWE-BROWSE-18: attribute name search aggregates across modules',
      (tester) async {
    final (controller, _) = await _loadedTree();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.enterText(
        find.byKey(const ValueKey('attr-name-search')), 'color');
    await tester.pumpAndSettle();

    // All three modules expose a `color` field; each is a distinct hit.
    expect(find.byKey(const ValueKey('attr-hit-primary-color')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('attr-hit-secondary-color')), findsOneWidget);
    expect(find.byKey(const ValueKey('attr-hit-header-color')), findsOneWidget);
    expect(find.text('Button › Primary'), findsOneWidget);
    expect(find.text('Card › Header'), findsOneWidget);
  });

  // TWE-BROWSE-19: the attribute value search narrows hits by value.
  testWidgets('TWE-BROWSE-19: attribute value search narrows by value',
      (tester) async {
    final (controller, _) = await _loadedTree();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    await tester.enterText(
        find.byKey(const ValueKey('attr-value-search')), 'blue');
    await tester.pumpAndSettle();

    // Only Primary's color is blue.
    expect(find.byKey(const ValueKey('attr-hit-primary-color')), findsOneWidget);
    expect(find.byKey(const ValueKey('attr-hit-secondary-color')), findsNothing);
    expect(find.byKey(const ValueKey('attr-hit-header-color')), findsNothing);
  });

  // TWE-BROWSE-20: the attribute search is scoped to the records the tree
  // currently shows — filtering the tree first narrows the attribute hits.
  testWidgets('TWE-BROWSE-20: attribute search is scoped to found modules',
      (tester) async {
    final (controller, _) = await _loadedTree();
    await _pump(tester, WebsiteContentBrowser(controller: controller));

    // Restrict the tree to Primary, then search attribute names.
    await tester.enterText(
        find.byKey(const ValueKey('tree-filter')), 'primary');
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('attr-name-search')), 'color');
    await tester.pumpAndSettle();

    // Only Primary's color is in scope; the hidden modules contribute nothing.
    expect(find.byKey(const ValueKey('attr-hit-primary-color')), findsOneWidget);
    expect(find.byKey(const ValueKey('attr-hit-secondary-color')), findsNothing);
    expect(find.byKey(const ValueKey('attr-hit-header-color')), findsNothing);
  });

  // TWE-BROWSE-21: the §9 item-1 groups editor renders existing groups, their
  // member chips, and the "Other modules" bucket for ungrouped modules.
  testWidgets('TWE-BROWSE-21: renders the groups editor for a component',
      (tester) async {
    final (controller, _) = await _loadedGroups(_buttonGroups);
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    // The component carries modules, so its tree node is an ExpansionTile;
    // select the component record itself via its "Fields" tile.
    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    expect(find.text('Module groups'), findsOneWidget);
    expect(find.byKey(const ValueKey('group-card-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-card-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-member-0-primary')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('group-member-0-secondary')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-member-1-icon')), findsOneWidget);
    // `badge` is in no group → "Other modules".
    expect(find.byKey(const ValueKey('groups-other-modules')), findsOneWidget);
    expect(find.byKey(const ValueKey('other-module-badge')), findsOneWidget);
  });

  // TWE-BROWSE-22: the Add-group button appends a new group and persists it.
  testWidgets('TWE-BROWSE-22: add group writes a new group to disk',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('add-group')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('New group'));
    expect(find.byKey(const ValueKey('group-card-2')), findsOneWidget);
  });

  // TWE-BROWSE-23: renaming a group label persists on submit.
  testWidgets('TWE-BROWSE-23: renaming a group label persists',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('group-label-0')),
            matching: find.byType(TextField)),
        'Calls to action');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('Calls to action'));
    // The original label is gone; the rest of the block is intact.
    expect(fs.files[uri], isNot(contains('Primary actions')));
    expect(fs.files[uri], contains('Helpers'));
  });

  // TWE-BROWSE-24: assigning a module via the Add-module menu writes it into
  // the group's members.
  testWidgets('TWE-BROWSE-24: assign a module via the add-member menu',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-add-member-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-assign-0-badge')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('members: [primary, secondary, badge]'));
    expect(find.byKey(const ValueKey('group-member-0-badge')), findsOneWidget);
  });

  // TWE-BROWSE-25: removing a member chip writes the removal.
  testWidgets('TWE-BROWSE-25: removing a member chip persists',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.tap(
        find.byKey(const ValueKey('group-member-remove-0-primary')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('members: [secondary]'));
    expect(find.byKey(const ValueKey('group-member-0-primary')), findsNothing);
    // `primary` is now ungrouped, so it surfaces under "Other modules".
    expect(find.byKey(const ValueKey('other-module-primary')), findsOneWidget);
  });

  // TWE-BROWSE-26: the move-down control reorders groups and persists.
  testWidgets('TWE-BROWSE-26: reordering groups persists the new order',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-down-0')));
    await tester.pumpAndSettle();

    final written = fs.files[uri]!;
    // "Helpers" now precedes "Primary actions" in the serialized block.
    expect(written.indexOf('Helpers'),
        lessThan(written.indexOf('Primary actions')));
  });

  // TWE-BROWSE-27: deleting a group removes it from disk and the UI.
  testWidgets('TWE-BROWSE-27: deleting a group persists the removal',
      (tester) async {
    final (controller, fs) = await _loadedGroups(_buttonGroups);
    final uri = Uri.file('/sites/a/content/components/button.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('group-delete-1')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], isNot(contains('Helpers')));
    expect(find.byKey(const ValueKey('group-card-1')), findsNothing);
    // `icon` was the deleted group's only member → now ungrouped.
    expect(find.byKey(const ValueKey('other-module-icon')), findsOneWidget);
  });

  // TWE-BROWSE-28: a stale member id (no matching module) raises the unknown-
  // member warning naming the offending id.
  testWidgets('TWE-BROWSE-28: a stale member id raises the unknown warning',
      (tester) async {
    final (controller, _) = await _loadedGroups(_buttonGroupsStale);
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Fields'));
    await tester.pumpAndSettle();

    final warning = find.byKey(const ValueKey('groups-unknown-warning'));
    expect(warning, findsOneWidget);
    expect(find.descendant(of: warning, matching: find.textContaining('ghost')),
        findsOneWidget);
  });

  // TWE-BROWSE-29: a component with no modules and no groups shows no groups
  // editor at all.
  testWidgets('TWE-BROWSE-29: a module-less component has no groups editor',
      (tester) async {
    final (controller, _) = await _loaded();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    expect(find.text('Module groups'), findsNothing);
  });

  // TWE-BROWSE-30: site-level copy files (home.md, news.md) appear together in
  // the tree as a "Site copy" group, distinct from per-entity copy files.
  testWidgets('TWE-BROWSE-30: site-level copy is surfaced in the tree',
      (tester) async {
    final (controller, _) = await _loadedSiteCopy();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    expect(find.byKey(const ValueKey('site-copy-home.md')), findsOneWidget);
    expect(find.byKey(const ValueKey('site-copy-news.md')), findsOneWidget);
    // The "Site copy" subtitle labels them as editorial copy.
    expect(find.text('Site copy'), findsNWidgets(2));
    // The per-entity component copy file is not surfaced as site-level copy.
    expect(find.byKey(const ValueKey('site-copy-button_component.md')),
        findsNothing);
  });

  // TWE-BROWSE-31: tapping a site-level copy file opens it through the open
  // seam (routes to tom_md_editor by its .md suffix).
  testWidgets('TWE-BROWSE-31: tapping news.md opens it through the seam',
      (tester) async {
    final (controller, _) = await _loadedSiteCopy();
    final opened = <Uri>[];
    final view = WebsiteContentBrowser(
      controller: controller,
      onOpenFile: opened.add,
    );
    await _pumpTall(tester, view);

    await tester.tap(find.byKey(const ValueKey('site-copy-news.md')));
    await tester.pumpAndSettle();

    expect(opened, [Uri.file('/sites/a/content/copy/news.md')]);
    // The detail pane names the site-level copy routing target.
    expect(find.textContaining('Site-level copy'), findsOneWidget);
  });

  // TWE-BROWSE-43: every copy file in content/copy/ is enumerated in the tree —
  // the site-level home/news files plus the per-entity component / module /
  // submodule / area copy AND a non-convention ("loose") file — so no copy file
  // is ever silently dropped (mirrors the §6b structure explorer completeness).
  testWidgets('TWE-BROWSE-43: the tree enumerates every copy file',
      (tester) async {
    final (controller, _) = await _loadedAllCopy();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    // Site-level copy stays under its own key/subtitle.
    expect(find.byKey(const ValueKey('site-copy-home.md')), findsOneWidget);
    expect(find.byKey(const ValueKey('site-copy-news.md')), findsOneWidget);
    // Per-entity / area / loose copy each get a tree tile.
    expect(find.byKey(const ValueKey('copy-button_component.md')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('copy-auth_login_module.md')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('copy-auth_login_basic_submodule.md')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('copy-marketing_area.md')), findsOneWidget);
    expect(find.byKey(const ValueKey('copy-orphan.md')), findsOneWidget);
    // Each tile's subtitle names what the file is copy for.
    expect(find.text('Component copy · button'), findsOneWidget);
    expect(find.text('Module copy · auth › login'), findsOneWidget);
    expect(find.text('Submodule copy · auth › login › basic'), findsOneWidget);
    expect(find.text('Area copy · marketing'), findsOneWidget);
    expect(find.text('Copy file (non-standard name)'), findsOneWidget);
  });

  // TWE-BROWSE-44: tapping a per-entity copy file opens it through the seam and
  // the detail pane names the entity it documents (not "Site-level copy").
  testWidgets('TWE-BROWSE-44: tapping per-entity copy opens it and names it',
      (tester) async {
    final (controller, _) = await _loadedAllCopy();
    final opened = <Uri>[];
    final view = WebsiteContentBrowser(
      controller: controller,
      onOpenFile: opened.add,
    );
    await _pumpTall(tester, view);

    await tester
        .tap(find.byKey(const ValueKey('copy-auth_login_module.md')));
    await tester.pumpAndSettle();

    expect(opened, [Uri.file('/sites/a/content/copy/auth_login_module.md')]);
    expect(find.textContaining('Module copy for "auth › login"'),
        findsOneWidget);
    expect(find.textContaining('Site-level copy'), findsNothing);
  });

  // TWE-BROWSE-32: selecting a standalone page surfaces its title / route
  // front-matter as editable inline fields (§9 item 3). The route is also shown
  // in the tree so the page's URL is visible without opening the pane.
  testWidgets('TWE-BROWSE-32: page pane surfaces editable title/route',
      (tester) async {
    final (controller, _) = await _loadedPage();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    // The route is visible in the tree as the page's subtitle.
    expect(find.text('/impressum'), findsWidgets);

    await tester.tap(find.text('impressum.md'));
    await tester.pumpAndSettle();

    // The front-matter scalars render as inline text fields keyed per name.
    expect(find.byKey(const ValueKey('page-field-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('page-field-route')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('page-field-input-title')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('page-field-input-route')), findsOneWidget);
  });

  // TWE-BROWSE-33: editing the route front-matter field persists on submit and
  // preserves the body (the @tom:override / @tom:managed regions round-trip).
  testWidgets('TWE-BROWSE-33: editing the route persists and preserves body',
      (tester) async {
    final (controller, fs) = await _loadedPage();
    final uri = Uri.file('/sites/a/content/pages/impressum.md');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('impressum.md'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('page-field-input-route')),
        '/legal/impressum');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final onDisk = fs.files[uri]!;
    expect(onDisk, contains('route: /legal/impressum'));
    expect(onDisk, contains('title: Impressum'));
    expect(onDisk, contains('Hand-authored legal text.'));
    expect(onDisk, contains('<!-- @tom:managed -->'));
    expect(onDisk, contains('Generated footer.'));
  });

  // TWE-BROWSE-34: the site.yaml pane offers a featured-component picker and a
  // live validation status. A blank `home.featured` is "(none)" and valid (§9
  // item 4) — the components page renders the flat grid.
  testWidgets('TWE-BROWSE-34: site pane shows the featured picker, valid green',
      (tester) async {
    final (controller, _) = await _loadedSiteConfig();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    // The picker is present and reads "(none)" (no featured component set).
    expect(find.byKey(const ValueKey('site-featured-dropdown')), findsOneWidget);
    expect(find.text('(none)'), findsOneWidget);
    // The empty featured validates green.
    expect(find.byKey(const ValueKey('site-validation-ok')), findsOneWidget);
    // Title is shown for context.
    expect(find.text('Alpha Site'), findsOneWidget);
  });

  // TWE-BROWSE-35: choosing a real component from the picker writes
  // `home.featured: <id>` to disk and re-validates green.
  testWidgets('TWE-BROWSE-35: picking a component writes home.featured',
      (tester) async {
    final (controller, fs) = await _loadedSiteConfig();
    final uri = Uri.file('/sites/a/content/site.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('site-featured-dropdown')));
    await tester.pumpAndSettle();
    // The dropdown lists the site's real component ids (button, card).
    await tester.tap(find.text('button').last);
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('featured: button'));
    // Other fields survive the line-precise edit.
    expect(fs.files[uri], contains('title: Alpha Site'));
    // A real component still validates green.
    expect(find.byKey(const ValueKey('site-validation-ok')), findsOneWidget);
  });

  // TWE-BROWSE-36: an unknown featured id loads (the value is selectable and
  // marked "(unknown)") and surfaces a non-fatal warning, never an error.
  testWidgets('TWE-BROWSE-36: an unknown featured id is a selectable warning',
      (tester) async {
    final (controller, _) = await _loadedSiteConfig(site: '''
title: Alpha Site
home:
  featured: ghost
''');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    // The unknown id is still selectable (so it is not silently dropped) and is
    // labelled as unknown.
    expect(find.text('ghost (unknown)'), findsOneWidget);
    // It surfaces as a warning row, not the green "valid" line.
    expect(find.byKey(const ValueKey('site-validation-issues')), findsOneWidget);
    expect(find.byKey(const ValueKey('site-validation-ok')), findsNothing);
    // The issue row renders its own text, the path and the core's message
    // (read below the editor's scope) as its parameters.
    expect(
      find.text('home.featured: featured references unknown component "ghost"'),
      findsOneWidget,
    );
  });

  // TWE-BROWSE-37: clearing the featured back to "(none)" leaves a blank key on
  // disk and re-validates green.
  testWidgets('TWE-BROWSE-37: clearing the featured writes a blank key',
      (tester) async {
    final (controller, fs) = await _loadedSiteConfig(site: '''
title: Alpha Site
home:
  featured: button
''');
    final uri = Uri.file('/sites/a/content/site.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('site-featured-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('(none)').last);
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('featured:'));
    expect(fs.files[uri], isNot(contains('featured: button')));
    expect(find.byKey(const ValueKey('site-validation-ok')), findsOneWidget);
  });

  // TWE-BROWSE-40 (§9 item 7): the site pane exposes a detailed-docs/API chip
  // editor — one chip per real component (button, card), selected when the
  // component is in the `detailedComponents` scope.
  testWidgets('TWE-BROWSE-40: site pane shows the detailed-components chips',
      (tester) async {
    final (controller, _) = await _loadedSiteConfig(site: '''
title: Alpha Site
detailedComponents: [button]
''');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('site-detailed-components')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('site-detailed-chip-button')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('site-detailed-chip-card')),
        findsOneWidget);
  });

  // TWE-BROWSE-41: toggling a chip on writes the expanded list to site.yaml and
  // re-parses in place.
  testWidgets('TWE-BROWSE-41: toggling a chip persists the new scope',
      (tester) async {
    final (controller, fs) = await _loadedSiteConfig(site: '''
title: Alpha Site
detailedComponents: [button]
''');
    final uri = Uri.file('/sites/a/content/site.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('site-detailed-chip-card')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('detailedComponents: [button, card]'));
    expect(controller.siteConfig!.detailedComponents, ['button', 'card']);
  });

  // TWE-BROWSE-42: when site.yaml has no detailedComponents key, toggling a chip
  // inserts the key (the scope becomes explicit).
  testWidgets('TWE-BROWSE-42: toggling a chip inserts the key when absent',
      (tester) async {
    // _siteBlankFeatured ships with no detailedComponents key.
    final (controller, fs) = await _loadedSiteConfig();
    final uri = Uri.file('/sites/a/content/site.yaml');
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('site.yaml'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('site-detailed-chip-button')));
    await tester.pumpAndSettle();

    expect(fs.files[uri], contains('detailedComponents: [button]'));
    expect(controller.siteConfig!.detailedComponents, ['button']);
  });

  // TWE-BROWSE-38 (§9 item 5 QA): a module whose repo root carries a README, a
  // LICENSE, and a release.md shows all three in a read-only "Repository
  // documents" section, each badged repo-sourced, with no edit/pin affordance.
  testWidgets(
      'TWE-BROWSE-38: a module README/LICENSE/release show badged read-only',
      (tester) async {
    final (controller, _) = await _loadedRepoDocs();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    // Select the Primary module (its repo root holds all three docs).
    await tester.tap(find.text('Primary'));
    await tester.pumpAndSettle();

    // The read-only section is present with all three doc rows and badges.
    expect(find.byKey(const ValueKey('repo-docs-primary')), findsOneWidget);
    for (final kind in ['readme', 'license', 'release']) {
      expect(find.byKey(ValueKey('repo-doc-primary-$kind')), findsOneWidget);
      expect(find.byKey(ValueKey('repo-doc-badge-primary-$kind')),
          findsOneWidget);
    }
    // Each badge reads "repo-sourced" (three rows).
    expect(find.text('repo-sourced'), findsNWidgets(3));
    // The discovered file name is surfaced for navigation: README's row shows
    // both the kind label ("README") and the actual file name ("README.md").
    expect(find.text('README'), findsOneWidget);
    expect(find.text('README.md'), findsOneWidget);
    // LICENSE / release.md: label and file name coincide, so each appears
    // twice (the kind label row + the monospace file-name line).
    expect(find.text('LICENSE'), findsNWidgets(2));
    expect(find.text('release.md'), findsNWidgets(2));

    // These are never offered for inline edit or pinning: the repo-docs section
    // carries no inline editor, no Pin/Unpin button, and no Open affordance.
    final section = find.byKey(const ValueKey('repo-docs-primary'));
    expect(find.descendant(of: section, matching: find.byType(TextField)),
        findsNothing);
    expect(
        find.descendant(of: section, matching: find.widgetWithText(TextButton, 'Pin')),
        findsNothing);
    expect(
        find.descendant(of: section, matching: find.byType(OutlinedButton)),
        findsNothing);
  });

  // TWE-BROWSE-39 (§9 item 6 QA): the managed `status` field surfaces the
  // maturity-ladder help in place, and that help names the `release.md` release
  // marker (never the old `RELEASED.md`).
  testWidgets('TWE-BROWSE-39: status field help names release.md, not RELEASED.md',
      (tester) async {
    final (controller, _) = await _loaded();
    await _pumpTall(tester, WebsiteContentBrowser(controller: controller));

    await tester.tap(find.text('Button'));
    await tester.pumpAndSettle();

    // The ladder hint is shown inline under the status field.
    expect(find.byKey(const ValueKey('status-ladder-hint')), findsOneWidget);
    // Its text names the release.md marker and the maturity ladder.
    final help =
        ForgeTextScope().text('content.field.statusLadderText.label');
    expect(help, contains('release.md'));
    expect(help, isNot(contains('RELEASED.md')));
    expect(help, contains('released'));
    expect(find.text(help), findsOneWidget);
    // The same text is the hint's tooltip (visible on hover too).
    final tooltip = tester.widget<Tooltip>(find.descendant(
        of: find.byKey(const ValueKey('status-ladder-hint')),
        matching: find.byType(Tooltip)));
    expect(tooltip.message, contains('release.md'));
  });

  // ui_authorization.md section 3: the view's elements graded in the scope
  // the package is mounted at.
  testWidgets('TWE-BROWSE-AUTH: none hides an element, disabled shows it '
      'without acting, read shows the value without choosing', (tester) async {
    const scope = 'tom_website_editor';
    await withAuthGrades(const {
      '$scope.content.attributeNameSearchField': TomAuthState.none,
      '$scope.content.filterSearchField': TomAuthState.disabled,
      '$scope.content.site.featuredSelect': TomAuthState.read,
    }, () async {
      final (controller, _) = await _loadedSiteConfig();
      final view = runInScopePath(
        scope,
        () => WebsiteContentBrowser(controller: controller),
      );
      await _pumpTall(tester, view);

      expect(find.byKey(const ValueKey('attr-name-search')), findsNothing);
      expect(find.byKey(const ValueKey('attr-value-search')), findsOneWidget);

      // The filter grades itself: shown, but takes no input.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tree-filter')),
          matching: find.byWidgetPredicate(
            (widget) => widget is AbsorbPointer && widget.absorbing,
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('site.yaml'));
      await tester.pumpAndSettle();
      final featured = tester.widget<DropdownButton<String?>>(
        find.byKey(const ValueKey('site-featured-dropdown')),
      );
      expect(featured.onChanged, isNull);
      expect(find.text('Home featured component'), findsOneWidget);
    });
  });
}
