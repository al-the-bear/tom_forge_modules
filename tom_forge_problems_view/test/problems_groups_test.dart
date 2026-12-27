// The Problems view's groups and filters: a file's findings grouped by
// source, each group folding (a burst folded at first), an info filter and
// a source filter, the filter held by the caller, and an application's own
// jump, group names and positions for findings that are not in files.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _range = ForgeTextRange(
  start: ForgeTextPosition(line: 2, column: 4),
  end: ForgeTextPosition(line: 2, column: 9),
);

ForgeDiagnostic _finding(
  Uri uri,
  String message, {
  ForgeSeverity severity = ForgeSeverity.error,
  String source = 'links',
}) => ForgeDiagnostic(
  uri: uri,
  range: _range,
  message: message,
  severity: severity,
  source: source,
);

/// A document of an application: no file, a locator.
final _notes = Uri.parse('webwork-doc://notes/main');
final _budget = Uri.parse('webwork-doc://budget/2027');

DefaultDiagnosticManager _findings() {
  final manager = DefaultDiagnosticManager();
  manager.createCollection('demo')
    ..set(_notes, [
      _finding(_notes, 'Broken link to Q3 report'),
      _finding(_notes, 'Script line 4 failed', source: 'scripts'),
      _finding(
        _notes,
        'Todo has no due date',
        severity: ForgeSeverity.info,
        source: 'todos',
      ),
    ])
    ..set(_budget, [
      for (var i = 0; i < 25; i++)
        _finding(
          _budget,
          'Cell C$i refers to a deleted sheet',
          severity: ForgeSeverity.warning,
          source: 'formulas',
        ),
    ]);
  return manager;
}

String _locatorName(Uri uri) => '${uri.host} / ${uri.pathSegments.join('/')}';

Finder _group(Uri uri, [String? source]) => find.byKey(
  ValueKey(
    source == null
        ? 'forge.problems.group.$uri'
        : 'forge.problems.group.$uri.$source',
  ),
);

/// Taps the tool-bar chip [key], scrolled into view first: the chips
/// scroll sideways when they are wider than their share of the bar.
Future<void> _tapChip(WidgetTester tester, String key) async {
  final chip = find.byKey(ValueKey(key));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
}

Future<ForgeProblemsView> _show(
  WidgetTester tester,
  DefaultDiagnosticManager manager, {
  ValueNotifier<ForgeProblemsFilter>? filter,
  ForgeProblemOpen? onOpen,
}) async {
  tester.view.physicalSize = const Size(1200, 520);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Developed and tested in the scope of its package's name.
  final view = runInScopePath(
    'tom_forge_problems_view',
    () => ForgeProblemsView(
      diagnosticManager: manager,
      onOpen: onOpen ?? (_) {},
      filter: filter,
      groupName: _locatorName,
      positionOf: (_) => null,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: Builder(builder: view.buildMain)),
    ),
  );
  await tester.pumpAndSettle();
  return view;
}

void main() {
  testWidgets('findings are grouped by document, then by source; a burst '
      'starts folded and opens on a tap', (tester) async {
    await _show(tester, _findings());

    expect(find.text('notes / main'), findsOneWidget);
    expect(_group(_notes, 'links'), findsOneWidget);
    expect(_group(_notes, 'scripts'), findsOneWidget);
    expect(_group(_notes, 'todos'), findsOneWidget);
    expect(find.text('Broken link to Q3 report'), findsOneWidget);
    // No position for a finding that is not in a file.
    expect(find.text('3:5'), findsNothing);

    // 25 findings: folded at first, its sources not shown.
    expect(find.text('budget / 2027'), findsOneWidget);
    expect(_group(_budget, 'formulas'), findsNothing);
    expect(find.textContaining('refers to a deleted sheet'), findsNothing);
    await tester.tap(_group(_budget));
    await tester.pumpAndSettle();
    // Its source group is a burst too: folded until opened.
    expect(_group(_budget, 'formulas'), findsOneWidget);
    expect(find.textContaining('refers to a deleted sheet'), findsNothing);
    await tester.tap(_group(_budget, 'formulas'));
    await tester.pumpAndSettle();
    expect(find.text('Cell C0 refers to a deleted sheet'), findsOneWidget);

    // A small group folds on a tap.
    await tester.tap(_group(_notes, 'scripts'));
    await tester.pumpAndSettle();
    expect(find.text('Script line 4 failed'), findsNothing);
    expect(find.text('Broken link to Q3 report'), findsOneWidget);
    await tester.tap(_group(_notes));
    await tester.pumpAndSettle();
    expect(find.text('Broken link to Q3 report'), findsNothing);
    expect(_group(_notes, 'links'), findsNothing);
  });

  testWidgets('the info filter and the source filter, held by the caller', (
    tester,
  ) async {
    final filter = ValueNotifier(const ForgeProblemsFilter());
    addTearDown(filter.dispose);
    await _show(tester, _findings(), filter: filter);
    expect(find.text('Info (1)'), findsOneWidget);

    await _tapChip(tester, 'forge.problems.severity.infos');
    await tester.pumpAndSettle();
    expect(filter.value.severity, ForgeProblemsSeverity.infos);
    expect(find.text('Todo has no due date'), findsOneWidget);
    expect(find.text('Broken link to Q3 report'), findsNothing);
    expect(find.text('budget / 2027'), findsNothing);

    await _tapChip(tester, 'forge.problems.severity.all');
    await _tapChip(tester, 'forge.problems.source.links');
    await tester.pumpAndSettle();
    expect(filter.value.hiddenSources, {'links'});
    expect(find.text('Broken link to Q3 report'), findsNothing);
    expect(find.text('Script line 4 failed'), findsOneWidget);

    // The caller changes the filter: the view follows (one filter per area).
    filter.value = const ForgeProblemsFilter(query: 'Script');
    await tester.pumpAndSettle();
    expect(find.text('Broken link to Q3 report'), findsNothing);
    expect(find.text('Todo has no due date'), findsNothing);
    expect(find.text('Script line 4 failed'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Script',
    );
  });

  testWidgets('a tap opens the finding through the application\'s jump', (
    tester,
  ) async {
    final opened = <ForgeDiagnostic>[];
    await _show(tester, _findings(), onOpen: opened.add);
    await tester.tap(find.text('Script line 4 failed'));
    await tester.pumpAndSettle();
    expect(opened.single.message, 'Script line 4 failed');
    expect(opened.single.uri, _notes);
  });

  test('the filter: severities, sources, search', () {
    final d = _finding(_notes, 'Broken link', source: 'links');
    const all = ForgeProblemsFilter();
    expect(all.shows(d, groupName: 'notes'), isTrue);
    expect(
      all
          .copyWith(severity: ForgeProblemsSeverity.infos)
          .shows(d, groupName: ''),
      isFalse,
    );
    expect(all.toggleSource('links').shows(d, groupName: ''), isFalse);
    expect(all.toggleSource('links').toggleSource('links'), all);
    expect(all.copyWith(query: 'notes').shows(d, groupName: 'notes'), isTrue);
    expect(all.copyWith(query: 'zzz').shows(d, groupName: 'notes'), isFalse);
    expect(
      all.copyWith(query: '(', regex: true).shows(d, groupName: ''),
      isTrue,
      reason: 'an unfinished regular expression filters nothing',
    );
    expect(ForgeProblemsSeverity.warnings.shows(ForgeSeverity.error), isTrue);
    expect(ForgeProblemsSeverity.infos.shows(ForgeSeverity.warning), isFalse);
  });

  group('goldens', () {
    testWidgets('grouped by document and source, a burst folded', (
      tester,
    ) async {
      await _show(tester, _findings());
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/problems_groups.png'),
      );
    });

    testWidgets('a source hidden and the burst opened', (tester) async {
      final filter = ValueNotifier(
        const ForgeProblemsFilter(hiddenSources: {'scripts'}),
      );
      addTearDown(filter.dispose);
      await _show(tester, _findings(), filter: filter);
      await tester.tap(_group(_budget));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/problems_source_hidden.png'),
      );
    });
  });
}
