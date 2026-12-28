// The live layout render, one implementation on every platform: this file
// imports no `dart:io` and reads no resource file, so it also runs in a
// browser — `flutter test --platform chrome
// test/layout_render_any_platform_test.dart`. The VM suite runs it. In a
// browser it fails until tom_d4rt stops reading `dart:io`'s
// `Platform.environment` on every execute (suggested to the d4rt quest,
// `d4rtwebrun1`); then it is the check that the web renders as natively.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_specs_document_editor/src/document/layout_render/layout_render.dart';

void main() {
  testWidgets('a layout\'s d4rt-flutter source is interpreted into a widget', (
    tester,
  ) async {
    const source = '''
import 'package:material_ui/material_ui.dart';

Widget build(BuildContext context) =>
    const Text('rendered on every platform');
''';
    Object? failure;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              try {
                return specRenderLayout(source, context);
              } on Object catch (error) {
                failure = error;
                return const SizedBox();
              }
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(failure, isNull, reason: '$failure');
    expect(find.text('rendered on every platform'), findsOneWidget);
  });
}
