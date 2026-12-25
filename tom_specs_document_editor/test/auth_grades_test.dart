// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

// The editor presents its elements' grades (the workspace guideline
// ui_authorization.md section 3): an element under `none` is not built, one
// under `disabled` is shown inactive, one under `read` shows its content and
// takes no input. One `none`, one `disabled` and one `read` element per
// component, graded under the package's name as an application mounts it.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

import 'support/review_store_support.dart';
import 'support/texts_support.dart';

/// The grade path of the element [id] of the package.
String _path(String id) => 'tom_specs_document_editor.$id';

/// A model with a content field, an enum and a list of complex items.
Map<String, dynamic> _modelJson() => {
  'roots': [
    {'type': 'DemoDoc', 'title': 'Demo Document', 'sectionId': 'D00'},
    {'type': 'OtherDoc', 'title': 'Other Document', 'sectionId': 'O00'},
  ],
  'classes': {
    'DemoDoc': {
      'name': 'DemoDoc',
      'sectionId': 'D00',
      'fields': [
        {'name': 'overview', 'kind': 'content', 'sectionId': 'D00-OVR'},
        {
          'name': 'status',
          'kind': 'enum',
          'sectionId': 'D00-ST',
          'enumValues': ['draft', 'final'],
        },
        {
          'name': 'items',
          'kind': 'list',
          'elementType': 'DemoItem',
          'elementIsComplex': true,
          'sectionId': 'D00-ITM',
        },
      ],
    },
    'DemoItem': {
      'name': 'DemoItem',
      'fields': [
        {'name': 'label', 'kind': 'content', 'sectionId': 'D01-LBL'},
      ],
    },
    'OtherDoc': {
      'name': 'OtherDoc',
      'sectionId': 'O00',
      'fields': [
        {'name': 'note', 'kind': 'content', 'sectionId': 'O00-N'},
      ],
    },
  },
};

/// A loaded controller over [_modelJson] with the overview filled, the
/// status set and one list item.
Future<SpecDocumentController> _controller() async {
  final controller = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future<SpecModel>.value(SpecModel.fromJson(_modelJson())),
    review: memoryReviewStore(),
  );
  await controller.ensureLoaded();
  controller
    ..setContent('D00/D00-OVR', 'Overview text')
    ..setContent('D00/D00-ST', 'draft');
  controller.addListItem('D00/D00-ITM');
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Switch _switch(WidgetTester tester, String key) =>
    tester.widget<Switch>(_key(key));

/// The [TextField] inside the widget keyed [key].
TextField _fieldIn(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(of: _key(key), matching: find.byType(TextField)).first,
);

void main() {
  group('the document tree', () {
    testWidgets('AG-1: none hides Add item, disabled leaves Remove item '
        'inactive, read shows a value without taking input', (tester) async {
      final c = await _controller();
      await withAuthGrades(
        {
          _path('tree.addItemButton'): TomAuthState.none,
          _path('tree.removeItemIconButton'): TomAuthState.disabled,
          _path('tree.valueField'): TomAuthState.read,
        },
        () async {
          await _pump(tester, SpecDocumentTree(controller: c, model: c.model));
          expect(_key('add-item:D00/D00-ITM'), findsNothing);
          final remove = tester.widget<IconButton>(
            find.byWidgetPredicate(
              (w) =>
                  w is IconButton &&
                  (w.key is ValueKey<String>) &&
                  (w.key! as ValueKey<String>).value.startsWith('remove-item:'),
            ),
          );
          expect(remove.onPressed, isNull);
          final value = _fieldIn(tester, 'content:D00/D00-OVR');
          expect(value.readOnly, isTrue);
          expect(find.text('Overview text'), findsOneWidget);
        },
      );
    });

    testWidgets('AG-2: at full grade every element takes input', (
      tester,
    ) async {
      final c = await _controller();
      await _pump(tester, SpecDocumentTree(controller: c, model: c.model));
      expect(_key('add-item:D00/D00-ITM'), findsOneWidget);
      expect(_fieldIn(tester, 'content:D00/D00-OVR').readOnly, isFalse);
    });
  });

  group('the pane\'s bars', () {
    testWidgets('AG-3: none hides Export md, disabled leaves Import md '
        'inactive, read leaves the strict and show-all switches '
        'unchangeable', (tester) async {
      final c = await _controller();
      await withAuthGrades(
        {
          _path('markdownTools.exportButton'): TomAuthState.none,
          _path('markdownTools.importButton'): TomAuthState.disabled,
          _path('markdownTools.strictSwitch'): TomAuthState.read,
          _path('markdownTools.showAllSwitch'): TomAuthState.read,
        },
        () async {
          await _pump(tester, SpecDocumentPane(controller: c));
          expect(find.text('Export md'), findsNothing);
          expect(find.text('Import md'), findsOneWidget);
          final import = tester.widget<TextButton>(
            find.ancestor(
              of: find.text('Import md'),
              matching: find.byWidgetPredicate((w) => w is TextButton),
            ),
          );
          expect(import.onPressed, isNull);
          expect(find.text('Strict'), findsOneWidget);
          expect(_switch(tester, 'spec-strict-validation').onChanged, isNull);
          expect(find.text('All marked text'), findsOneWidget);
          expect(_switch(tester, 'spec-show-all-marked').onChanged, isNull);
        },
      );
    });

    testWidgets('AG-4: the mode bar: none hides search, disabled leaves the '
        'next review item inactive, read leaves collapsing closed', (
      tester,
    ) async {
      final c = await _controller();
      await withAuthGrades(
        {
          _path('modes.searchIconButton'): TomAuthState.none,
          _path('modes.nextItemIconButton'): TomAuthState.disabled,
          _path('modes.collapseSelect'): TomAuthState.read,
          _path('modes.trackChangesChip'): TomAuthState.none,
        },
        () async {
          await _pump(tester, SpecDocumentPane(controller: c));
          expect(_key('editor-search'), findsNothing);
          expect(_key('editor-track-changes'), findsNothing);
          expect(
            tester.widget<IconButton>(_key('review-next')).onPressed,
            isNull,
          );
          expect(
            tester
                .widget<PopupMenuButton<int?>>(_key('editor-collapse'))
                .enabled,
            isFalse,
          );
        },
      );
    });
  });

  group('the search bar', () {
    testWidgets('AG-5: none hides the class select, disabled leaves the case '
        'chip inactive, read leaves the text field closed', (tester) async {
      final c = await _controller();
      final session = SpecEditorSession(controller: c);
      addTearDown(session.dispose);
      await withAuthGrades(
        {
          _path('search.classSelect'): TomAuthState.none,
          _path('search.caseChip'): TomAuthState.disabled,
          _path('search.textField'): TomAuthState.read,
        },
        () async {
          await _pump(tester, SpecSearchBar(session: session));
          expect(_key('search-class'), findsNothing);
          expect(
            tester.widget<FilterChip>(_key('search-case')).onSelected,
            isNull,
          );
          expect(
            tester.widget<TextField>(_key('search-text')).enabled,
            isFalse,
          );
          expect(find.text('Search'), findsOneWidget);
        },
      );
    });

    testWidgets('AG-6: none on the search button removes the bar', (
      tester,
    ) async {
      final c = await _controller();
      final session = SpecEditorSession(controller: c);
      addTearDown(session.dispose);
      await withAuthGrades(
        {_path('search.searchButton'): TomAuthState.none},
        () async {
          await _pump(tester, SpecSearchBar(session: session));
          expect(_key('spec-search-bar'), findsNothing);
        },
      );
    });
  });

  group('the reading options', () {
    testWidgets('AG-7: none hides the reading column, disabled leaves smaller '
        'text inactive, read leaves the secondary prose choice fixed', (
      tester,
    ) async {
      final c = await _controller();
      final session = SpecEditorSession(controller: c);
      addTearDown(session.dispose);
      await withAuthGrades(
        {
          _path('reading.columnChip'): TomAuthState.none,
          _path('reading.smallerTextIconButton'): TomAuthState.disabled,
          _path('reading.secondarySelect'): TomAuthState.read,
        },
        () async {
          await _pump(tester, SpecReadingOptionsBar(reading: session.reading));
          expect(_key('reading-column'), findsNothing);
          expect(
            tester.widget<IconButton>(_key('reading-smaller')).onPressed,
            isNull,
          );
          expect(
            tester
                .widget<DropdownButton<SpecSecondaryProse>>(
                  _key('reading-secondary'),
                )
                .onChanged,
            isNull,
          );
          expect(find.text('Empty sections'), findsOneWidget);
        },
      );
    });
  });

  group('the review controls', () {
    testWidgets('AG-8: none hides the edit button, disabled leaves the '
        'reviewed toggle inactive, read leaves the dialog\'s flags fixed', (
      tester,
    ) async {
      final store = memoryReviewStore();
      Widget controls() => ReviewControls(
        store: store,
        path: 'D00/D00-OVR',
        nodeLabel: 'Overview',
        texts: specDocumentTestTexts(),
      );
      await withAuthGrades(
        {
          _path('review.editIconButton'): TomAuthState.none,
          _path('review.reviewedIconButton'): TomAuthState.disabled,
        },
        () async {
          await _pump(tester, controls());
          expect(find.byIcon(Icons.edit_note), findsNothing);
          final toggle = tester.widget<InkWell>(
            find.ancestor(
              of: find.byIcon(Icons.check_circle_outline),
              matching: find.byType(InkWell),
            ),
          );
          expect(toggle.onTap, isNull);
        },
      );
      await withAuthGrades(
        {_path('review.stopHereCheckbox'): TomAuthState.read},
        () async {
          await _pump(tester, controls());
          await tester.tap(find.byIcon(Icons.edit_note));
          await tester.pumpAndSettle();
          expect(find.text('Review node'), findsOneWidget);
          final stop = tester.widget<CheckboxListTile>(
            find.ancestor(
              of: find.text('Stop here'),
              matching: find.byType(CheckboxListTile),
            ),
          );
          expect(stop.onChanged, isNull);
          final details = tester.widget<CheckboxListTile>(
            find.ancestor(
              of: find.text('Add details'),
              matching: find.byType(CheckboxListTile),
            ),
          );
          expect(details.onChanged, isNotNull);
        },
      );
    });
  });

  group('the root navigator', () {
    testWidgets('AG-9: none removes the roots, disabled leaves them '
        'unselectable', (tester) async {
      final c = await _controller();
      await withAuthGrades(
        {_path('navigator.rootTile'): TomAuthState.none},
        () async {
          await _pump(tester, RootNavigatorList(controller: c));
          expect(find.byType(ListTile), findsNothing);
        },
      );
      await withAuthGrades(
        {_path('navigator.rootTile'): TomAuthState.disabled},
        () async {
          await _pump(tester, RootNavigatorList(controller: c));
          final tiles = tester.widgetList<ListTile>(find.byType(ListTile));
          expect(tiles, isNotEmpty);
          expect(tiles.every((t) => t.onTap == null), isTrue);
        },
      );
    });
  });

  group('the Markdown dialogs', () {
    testWidgets('AG-10: none hides Save to file, read leaves the import field '
        'closed, disabled leaves Import inactive', (tester) async {
      final c = await _controller();
      await withAuthGrades(
        {_path('markdownExport.saveButton'): TomAuthState.none},
        () async {
          await _pump(
            tester,
            MarkdownExportDialog(controller: c, roots: c.model.roots),
          );
          expect(find.text('Export markdown'), findsOneWidget);
          expect(find.text('Save to file…'), findsNothing);
        },
      );
      await withAuthGrades(
        {
          _path('markdownImport.markdownField'): TomAuthState.read,
          _path('markdownImport.importButton'): TomAuthState.disabled,
        },
        () async {
          await _pump(tester, MarkdownImportDialog(controller: c));
          expect(
            tester.widget<TextField>(find.byType(TextField)).readOnly,
            isTrue,
          );
          final import = tester.widget<FilledButton>(find.byType(FilledButton));
          expect(import.onPressed, isNull);
        },
      );
    });
  });
}
