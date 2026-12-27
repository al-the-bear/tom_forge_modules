// The live render of Flutter-layout content (tom_specs_editor_specification.md
// §13 k, OE-3a): a layout interpreted by FlutterD4rt under a material_ui
// host, sandboxed (no permission granted), a failing layout shown with its
// reason and its source, and the render following the source.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

const _render = ValueKey('spec.layoutPreview.render');
const _note = ValueKey('spec.layoutPreview.note');

Future<void> _show(WidgetTester tester, String source) async {
  final texts = runInScopePath(
    'tom_specs_document_editor',
    () => SpecDocumentTexts(),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SpecLayoutPreview(texts: texts, source: source),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _noteText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(_note)).data!;

void main() {
  testWidgets('a layout is rendered live under a material_ui host, its '
      'source below it', (tester) async {
    const source = '''
import 'package:material_ui/material_ui.dart';

Widget build(BuildContext context) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    const Text('Order summary'),
    // A ListTile needs a Material ancestor and MaterialLocalizations: the
    // preview's material_ui host gives it both.
    ListTile(
      title: const Text('Total'),
      trailing: Icon(Icons.shopping_cart),
    ),
  ],
);
''';
    await _show(tester, source);
    expect(_noteText(tester), 'Flutter layout — live preview');
    expect(
      find.descendant(
        of: find.byKey(_render),
        matching: find.text('Order summary'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(_render), matching: find.byType(ListTile)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining("Text('Order summary')"), findsOneWidget);
  });

  testWidgets('a layout that does not parse shows why, and its source', (
    tester,
  ) async {
    const source = 'Widget build(BuildContext context) => Text(';
    await _show(tester, source);
    expect(_noteText(tester), startsWith('Flutter layout — not rendered: '));
    expect(find.byKey(_render), findsNothing);
    expect(find.text(source), findsOneWidget);
  });

  testWidgets('a layout without a build function shows why', (tester) async {
    await _show(tester, 'int answer() => 42;');
    expect(_noteText(tester), startsWith('Flutter layout — not rendered: '));
    expect(find.byKey(_render), findsNothing);
  });

  testWidgets('the render is sandboxed: a layout that writes a file is '
      'refused and writes nothing', (tester) async {
    final dir = Directory.systemTemp.createTempSync('spec_layout_sandbox');
    addTearDown(() => dir.deleteSync(recursive: true));
    final target = '${dir.path}/written.txt';
    final source =
        '''
import 'dart:io';
import 'package:material_ui/material_ui.dart';

Widget build(BuildContext context) {
  File('$target').writeAsStringSync('escaped');
  return const Text('wrote');
}
''';
    await _show(tester, source);
    expect(_noteText(tester), startsWith('Flutter layout — not rendered: '));
    // Refused for the permission it lacks, not for any other reason.
    expect(_noteText(tester), contains('Access to dart:io requires'));
    expect(find.text('wrote'), findsNothing);
    expect(File(target).existsSync(), isFalse);
  });

  testWidgets('the render follows the source; an empty source shows none', (
    tester,
  ) async {
    const first = '''
import 'package:material_ui/material_ui.dart';
Widget build(BuildContext context) => const Text('First');
''';
    const second = '''
import 'package:material_ui/material_ui.dart';
Widget build(BuildContext context) => const Text('Second');
''';
    await _show(tester, first);
    expect(find.text('First'), findsOneWidget);
    await _show(tester, second);
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await _show(tester, '');
    expect(find.byKey(_render), findsNothing);
    expect(find.text('(empty)'), findsOneWidget);
  });
}
