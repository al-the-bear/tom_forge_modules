import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_yaml_editor_test/main.dart';

void main() {
  testWidgets('the demo shows the YAML editor in its words', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // The texts the demo assembled (buildkit :tom-resources), installed as
    // main installs them before the first widget.
    await tester.runAsync(installDemoTexts);
    await tester.pumpWidget(const YamlEditorTestApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tree mode'), findsOneWidget);
    expect(find.byTooltip('Switch to text mode'), findsOneWidget);
  });
}
