/// webwork darteditorline1 — an error's tooltip names its place in the
/// package's words (`tooltip.lineText` in `lib/resources/tom_dart_editor_en.json`),
/// not a label built in code.
library;

import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_dart_editor/tom_dart_editor.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _error = CodeError(
  message: 'Undefined name boom.',
  line: 2,
  column: 3,
  offset: 16,
  length: 4,
  severity: 'ERROR',
  code: 'undefined_identifier',
);

/// Hovers the mouse along line 2 of the editor until the error's tooltip
/// opens; answers whether it did.
Future<bool> _hoverLineTwo(WidgetTester tester) async {
  final region = find.byWidgetPredicate(
    (w) => w is MouseRegion && w.onHover != null,
  );
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(gesture.removePointer);
  await gesture.addPointer(location: Offset.zero);
  for (final candidate in region.evaluate()) {
    final box = candidate.renderObject! as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero);
    for (var y = 0.0; y < 80; y += 4) {
      for (final x in const [20.0, 40.0, 60.0]) {
        await gesture.moveTo(topLeft + Offset(x, y));
        await tester.pump();
        if (find.text(_error.message).evaluate().isNotEmpty) return true;
      }
    }
  }
  return false;
}

Future<void> _pumpWithError(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = DartCodeController(
    initialCode: 'void main() {\n  boom;\n}\n',
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: runInScopePath(
          'tom_dart_editor',
          () => DartCodeEditor(controller: controller, errors: const [_error]),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('DARTEDITORLINE1-2: the label is the resource\'s entry, not a '
      'sentence in code', (tester) async {
    // The package's texts with the entry worded otherwise, standing in for
    // another language: the tooltip can only show these words if it reads
    // the entry.
    final texts = jsonDecode(
      jsonEncode(PackageTexts.load('tom_dart_editor').mountedAt()),
    ) as Map<String, dynamic>;
    ((texts['tom_dart_editor'] as Map).putIfAbsent('tooltip', () => {})
        as Map)['lineText'] = {
      'label': r'Zeile ${line}, Spalte ${column}',
    };
    installTexts(texts);
    await _pumpWithError(tester);

    expect(await _hoverLineTwo(tester), isTrue, reason: 'no tooltip opened');
    expect(find.text('Zeile 2, Spalte 3'), findsOneWidget);
    expect(find.text('Line 2:3'), findsNothing);
  });

  testWidgets('DARTEDITORLINE1-1: the error tooltip names the line and column '
      'in the package\'s words', (tester) async {
    await _pumpWithError(tester);

    expect(await _hoverLineTwo(tester), isTrue, reason: 'no tooltip opened');
    // The entry's wording (`tooltip.lineText`), filled with the error's
    // place.
    expect(find.text('Line 2:3'), findsOneWidget);
  });

  testWidgets(
    'DARTEDITORLINE1-3: a wording of the place wider than the tooltip '
    'shortens instead of overflowing',
    (tester) async {
      final texts = jsonDecode(
        jsonEncode(PackageTexts.load('tom_dart_editor').mountedAt()),
      ) as Map<String, dynamic>;
      ((texts['tom_dart_editor'] as Map).putIfAbsent('tooltip', () => {})
          as Map)['lineText'] = {
        'label': 'x' * 400,
      };
      installTexts(texts);
      await _pumpWithError(tester);

      expect(await _hoverLineTwo(tester), isTrue, reason: 'no tooltip opened');
      expect(tester.takeException(), isNull);
    },
  );
}
