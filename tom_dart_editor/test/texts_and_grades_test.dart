/// The Dart editor in its words and grades (the workspace guidelines
/// `i18n.md` and `ui_authorization.md`).
///
/// The editor is constructed under `tom_dart_editor`'s scope, as Webwork
/// constructs it (Tom Forge's adapter below its own scope), and reads its
/// words from `lib/resources/tom_dart_editor_en.json` there; its tool bar is
/// graded by the elements `lib/resources/tom_dart_editor_auth.json`
/// declares, and its own element honours the read grade. One test mounts the
/// package under a nested scope.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _package = 'tom_dart_editor';
const _errorMarkers = 'Show/hide error markers & underlines';

Future<DartCodeController> _pump(
  WidgetTester tester, {
  String scope = _package,
  String code = 'void main() {}\n',
}) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = DartCodeController(initialCode: code);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
        body: runInScopePath(
          scope,
          () => DartCodeEditor(
            controller: controller,
            // The Open Reference button shows with an analyzer behind it.
            onCompletionRequest: (code, offset, prefix) async => const [],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

InkWell _toggle(WidgetTester tester, String tooltip) => tester.widget<InkWell>(
      find
          .descendant(
              of: find.byTooltip(tooltip), matching: find.byType(InkWell))
          .first,
    );

TextField _field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first);

void main() {
  group('words', () {
    testWidgets('the tool bar and the hint read the package\'s texts', (
      tester,
    ) async {
      await _pump(tester);
      for (final label in const [
        'Auto-complete',
        'Err',
        'Err tip',
        'Warn',
        'Warn tip',
        'Info',
        'Info tip',
        'Pop ↓',
        'Open Reference',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byTooltip('Open API Reference (Ctrl+R)'), findsOneWidget);
      await _pump(tester, code: '');
      expect(_field(tester).decoration?.hintText, 'Enter Dart code...');
    });

    testWidgets('the API reference dialog reads the editor\'s words', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.text('Open Reference'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close (Esc)'), findsOneWidget);
      expect(find.text('All packages'), findsOneWidget);
      expect(find.text('Select an item to view details'), findsOneWidget);
    });

    test(
        'the actions and their descriptors take the words of the scope they '
        'are made in', () {
      runInScopePath(_package, () {
        expect(
          DartEditorActions.triggerCompletion().label,
          'Trigger Completion',
        );
        final reference = DartEditorActions.descriptors.last;
        expect(reference.label, 'Open Reference');
        expect(reference.category, 'Dart Editor');
        expect(reference.description, 'Open the API reference dialog');
      });
    });
  });

  group('grades', () {
    testWidgets('the editor graded none draws nothing', (tester) async {
      await withAuthGrades(
        {'$_package.editor.dartEditor': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.byType(TextField), findsNothing);
          expect(find.text('Auto-complete'), findsNothing);
        },
      );
    });

    testWidgets(
        'the editor graded read is read-only; the tool bar\'s view '
        'toggles keep working', (tester) async {
      await withAuthGrades(
        {'$_package.editor.dartEditor': TomAuthState.read},
        () async {
          await _pump(tester);
          expect(_field(tester).readOnly, isTrue);
          expect(_toggle(tester, _errorMarkers).onTap, isNotNull);
        },
      );
      await _pump(tester);
      expect(_field(tester).readOnly, isFalse);
    });

    testWidgets(
        'a tool bar toggle graded none is not shown; disabled says it '
        'is not permitted', (tester) async {
      await withAuthGrades(
        {
          '$_package.toolbar.autoCompleteButton': TomAuthState.none,
          '$_package.toolbar.errorMarkersButton': TomAuthState.disabled,
        },
        () async {
          await _pump(tester);
          expect(find.text('Auto-complete'), findsNothing);
          expect(find.text('Err'), findsOneWidget);
          expect(find.byTooltip(_errorMarkers), findsNothing);
          expect(_toggle(tester, 'You may not change this').onTap, isNull);
        },
      );
    });

    testWidgets('the Open Reference button graded none is not shown', (
      tester,
    ) async {
      await withAuthGrades(
        {'$_package.toolbar.openReferenceButton': TomAuthState.none},
        () async {
          await _pump(tester);
          expect(find.text('Open Reference'), findsNothing);
          expect(find.text('Auto-complete'), findsOneWidget);
        },
      );
    });
  });

  testWidgets(
      'mounted under a nested scope, the editor reads its words '
      'there', (tester) async {
    PackageTexts.load(_package).install('host.tom_dart_editor');
    await _pump(tester, scope: 'host.tom_dart_editor');
    expect(find.text('Auto-complete'), findsOneWidget);
    expect(find.text('Open Reference'), findsOneWidget);
  });
}
